#!/usr/bin/env python3
"""Generates the KursbulKit API layer from the kursbul-api Java sources.

    python3 tools/generate-api.py [path/to/kursbul-api]      (default: ../kursbul-api next to this repo)

Reads the non-admin controllers, the DTO records and the enums, and writes
KursbulKit/Sources/KursbulKit/Generated/{APIModels,APIEnums,APIEndpoints}.swift.

Only endpoints the hand-written kit code does not wrap yet are generated, so the hand-written wrappers win.
Types are resolved like Java does: nested type of the same file, then imports, then the same package,
then a unique name anywhere. Swift names are the Java names; nested types get their outer type as prefix, a top-level clash the package.

Response fields are optional unless they are Java primitives or the record's UUID `id`, because the API leaves
nothing out on purpose but a null must never fail a whole answer. Request fields are required when the Java field
is a primitive or carries @NotNull / @NotBlank / @NotEmpty.
"""
import glob
import os
import re
import sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
API_REPO = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(REPO), 'kursbul-api')
API = os.path.join(API_REPO, 'src/main/java/com/kursbul/api')
KIT = os.path.join(REPO, 'KursbulKit/Sources/KursbulKit')
OUT = os.path.join(KIT, 'Generated')

SKIP_CONTROLLERS = {'AppleAndroidController', 'TwoFactorController', 'StoreNotificationController', 'RobotsController'}
SKIP_PATHS = [r'^admin', r'^auth/2fa', r'^auth/apple/notifications$']
PUBLIC = [r'^reference/', r'^legal/versions$', r'^courses/search$', r'^courses/map', r'^courses/\{[^}]+\}/public$',
          r'^providers/search$', r'^providers/\{[^}]+\}/public$', r'^courses/\{[^}]+\}/events/']
SWIFT_KEYWORDS = {'default', 'in', 'class', 'protocol', 'extension', 'operator', 'repeat', 'return', 'self', 'Self',
                  'internal', 'public', 'private', 'import', 'is', 'as', 'case', 'switch', 'where', 'while', 'for',
                  'func', 'let', 'var', 'struct', 'enum', 'static', 'subscript', 'init', 'deinit', 'super', 'throw',
                  'throws', 'true', 'false', 'nil', 'if', 'else', 'guard', 'defer', 'do', 'catch', 'try', 'break',
                  'continue', 'fallthrough', 'associatedtype', 'typealias', 'inout', 'rethrows', 'Type', 'Protocol',
                  'description', 'hashValue'}
SIMPLE = {'UUID': 'UUID', 'String': 'String', 'int': 'Int', 'Integer': 'Int', 'long': 'Int', 'Long': 'Int',
          'short': 'Int', 'Short': 'Int', 'boolean': 'Bool', 'Boolean': 'Bool', 'double': 'Double', 'Double': 'Double',
          'float': 'Double', 'Float': 'Double', 'BigDecimal': 'Decimal', 'Instant': 'Date', 'OffsetDateTime': 'Date',
          'ZonedDateTime': 'Date', 'LocalDate': 'LocalDate', 'LocalTime': 'String', 'LocalDateTime': 'String',
          'Duration': 'String', 'Period': 'String', 'YearMonth': 'String', 'Year': 'Int', 'Object': 'JSONValue',
          'JsonNode': 'JSONValue', 'byte[]': 'String', 'Character': 'String', 'char': 'String'}
PRIMITIVE = {'int', 'long', 'boolean', 'double', 'float', 'short'}
REQUIRED_ANN = {'NotNull', 'NotBlank', 'NotEmpty'}


# ------------------------------------------------------------------ Java text helpers
def strip_comments(s):
    """Drops comments; hides the special characters inside string literals (restored by unq)."""
    out, i, n = [], 0, len(s)
    while i < n:
        if s.startswith('/*', i):
            j = s.find('*/', i + 2)
            i = n if j < 0 else j + 2
        elif s.startswith('//', i):
            j = s.find('\n', i)
            i = n if j < 0 else j
        elif s.startswith('"""', i):
            j = s.find('"""', i + 3)
            out.append('""')
            i = n if j < 0 else j + 3
        elif s[i] == '"':
            j = i + 1
            while j < n and s[j] != '"':
                j += 2 if s[j] == '\\' else 1
            lit = s[i + 1:j]
            for a, b in HIDE:
                lit = lit.replace(a, b)
            out.append('"' + lit + '"')
            i = j + 1
        elif s[i] == "'":
            j = s.find("'", i + (3 if s[i + 1] == '\\' else 2))
            out.append("'x'")
            i = j + 1
        else:
            out.append(s[i])
            i += 1
    return ''.join(out)


HIDE = [('(', '\x01'), (')', '\x02'), (',', '\x03'), ('{', '\x04'), ('}', '\x05'), (';', '\x06'), ('@', '\x07')]


def unq(s):
    for a, b in HIDE:
        s = s.replace(b, a)
    return s


def split_top(s, sep=','):
    out, depth, cur = [], 0, ''
    for ch in s:
        if ch in '<({[':
            depth += 1
        elif ch in '>)}]':
            depth -= 1
        if ch == sep and depth == 0:
            out.append(cur)
            cur = ''
        else:
            cur += ch
    if cur.strip():
        out.append(cur)
    return out


def strip_annotations(s):
    res, i = '', 0
    while i < len(s):
        if s[i] == '@':
            j = i + 1
            while j < len(s) and (s[j].isalnum() or s[j] in '._'):
                j += 1
            k = j
            while k < len(s) and s[k] == ' ':
                k += 1
            if k < len(s) and s[k] == '(':
                k = matching(s, k, '(', ')') + 1
                i = k
            else:
                i = j
            continue
        res += s[i]
        i += 1
    return res


def matching(s, start, open_ch, close_ch):
    depth = 0
    for i in range(start, len(s)):
        if s[i] == open_ch:
            depth += 1
        elif s[i] == close_ch:
            depth -= 1
            if depth == 0:
                return i
    raise ValueError('unbalanced')


# ------------------------------------------------------------------ Java model
class JType:
    """A record or an enum, with where it lives (for name resolution)."""

    def __init__(self, kind, name, pkg, outer, path):
        self.kind, self.name, self.pkg, self.outer, self.path = kind, name, pkg, outer, path
        self.fields, self.constants, self.imports = [], [], {}
        self.swift = None

    @property
    def qual(self):
        return f'{self.pkg}.{self.outer + "." if self.outer else ""}{self.name}'


types = {}                     # qualified name -> JType
by_simple = defaultdict(list)  # simple name -> [JType]
file_ctx = {}                  # path -> (pkg, imports)


def parse_file(path):
    raw = open(path, encoding='utf-8').read()
    text = strip_comments(raw)
    pkg = re.search(r'^\s*package\s+([\w.]+);', text, re.M).group(1)
    imports = {m.group(1).split('.')[-1]: m.group(1) for m in re.finditer(r'^\s*import\s+([\w.]+);', text, re.M)}
    file_ctx[path] = (pkg, imports)
    top = os.path.basename(path)[:-5]
    # records (top-level and nested; the outer one is the file's top-level type)
    for m in re.finditer(r'\brecord\s+(\w+)\s*(<[^>]*>)?\s*\(', text):
        name = m.group(1)
        if m.group(2):
            continue  # generic records (PageResponse) are hand-written in the kit
        close = matching(text, m.end() - 1, '(', ')')
        t = JType('record', name, pkg, None if name == top else top, path)
        t.imports = imports
        for comp in split_top(text[m.end():close]):
            ann = set(re.findall(r'@(\w+)', comp))
            clean = re.sub(r'\bfinal\b', '', strip_annotations(comp)).strip()
            parts = clean.rsplit(None, 1)
            if len(parts) == 2:
                t.fields.append((parts[1], parts[0].replace(' ', ''), ann))
        register(t)
    for m in re.finditer(r'\benum\s+(\w+)\s*(?:implements[^{]*)?\{', text):
        name = m.group(1)
        end = matching(text, m.end() - 1, '{', '}')
        head = text[m.end():end].split(';')[0]
        consts = []
        for c in split_top(head):
            mm = re.match(r'\s*([A-Z][A-Z0-9_]*)', strip_annotations(c))
            if mm:
                consts.append(mm.group(1))
        if consts:
            t = JType('enum', name, pkg, None if name == top else top, path)
            t.constants = consts
            register(t)


def register(t):
    types[t.qual] = t
    by_simple[t.name].append(t)


for f in glob.glob(API + '/**/*.java', recursive=True):
    if '/admin/' in f:
        continue
    parse_file(f)

DAY = JType('enum', 'DayOfWeek', 'java.time', None, '')
DAY.constants = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY', 'SUNDAY']


def resolve(name, path, outer_top):
    """The JType for a Java type name seen in `path` (inside top-level type `outer_top`), or None."""
    if name == 'DayOfWeek':
        return DAY
    pkg, imports = file_ctx[path]
    if '.' in name:  # Outer.Inner
        outer, inner = name.split('.')[-2:]
        o = resolve(outer, path, outer_top)
        if o:
            return types.get(f'{o.pkg}.{o.name}.{inner}')
        return None
    if outer_top and f'{pkg}.{outer_top}.{name}' in types:
        return types[f'{pkg}.{outer_top}.{name}']
    if name in imports:
        q = imports[name]
        if q in types:
            return types[q]
        # import of a nested type: pkg.Outer.Inner
        return types.get(q) or next((t for t in by_simple[name] if t.qual.endswith(q.split('.', 4)[-1])), None)
    if f'{pkg}.{name}' in types:
        return types[f'{pkg}.{name}']
    cands = [t for t in by_simple[name] if t.outer is None] or by_simple[name]
    return cands[0] if len(cands) == 1 else None


# ------------------------------------------------------------------ controllers
def norm_path(p):
    p = re.sub(r'\{([^}:]+)(:[^}]*)?\}', r'{\1}', p)
    p = re.sub(r'/+', '/', p).strip('/')
    return re.sub(r'^api/v1/?', '', p)


endpoints = []
for f in sorted(glob.glob(API + '/controller/**/*Controller.java', recursive=True)):
    if '/admin/' in f:
        continue
    cname = os.path.basename(f)[:-5]
    if cname in SKIP_CONTROLLERS:
        continue
    text = strip_comments(open(f, encoding='utf-8').read())
    m = re.search(r'@RequestMapping\((?:[^)]*?(?:value|path)\s*=\s*)?\s*"([^"]*)"', text)
    base = unq(m.group(1)) if m else ''
    for mm in re.finditer(r'@(Get|Post|Put|Delete)Mapping\b', text):
        verb, i, arg = mm.group(1).upper(), mm.end(), ''
        if i < len(text) and text[i] == '(':
            close = matching(text, i, '(', ')')
            arg, i = text[i + 1:close], close + 1
        arg = re.sub(r'(produces|consumes)\s*=\s*(\{[^}]*\}|[\w.]+)', '', arg)
        paths = [unq(x) for x in re.findall(r'"([^"]*)"', arg)] or ['']
        sig = re.search(r'public\s+([\w<>\[\], ?.]+?)\s+(\w+)\s*\(', text[i:])
        ret, mname = sig.group(1).replace(' ', ''), sig.group(2)
        pstart = i + sig.end() - 1
        params = []
        for p in split_top(text[pstart + 1:matching(text, pstart, '(', ')')]):
            ann = {a: (v or '') for a, v in re.findall(r'@(\w+)(?:\(([^)]*)\))?', p)}
            parts = strip_annotations(p).strip().rsplit(None, 1)
            if len(parts) != 2:
                continue
            ptype, pname = parts[0].replace(' ', ''), parts[1]
            if {'AuthenticationPrincipal', 'RequestHeader'} & ann.keys() or ptype in (
                    'HttpServletRequest', 'HttpServletResponse', 'Authentication', 'Locale'):
                continue
            if 'PathVariable' in ann:
                params.append(('path', pname, ptype, True))
            elif 'RequestBody' in ann:
                params.append(('body', pname, ptype, True))
            elif 'RequestPart' in ann or ptype == 'MultipartFile':
                qn = re.search(r'"([^"]+)"', unq(ann.get('RequestPart') or ann.get('RequestParam') or ''))
                params.append(('file', qn.group(1) if qn else pname, ptype, True))
            elif 'RequestParam' in ann:
                a = unq(ann['RequestParam'])
                qn = re.search(r'(?:value|name)\s*=\s*"([^"]+)"', a) or re.match(r'\s*"([^"]+)"', a)
                required = not ('required=false' in a.replace(' ', '') or 'defaultValue' in a)
                params.append(('query', qn.group(1) if qn else pname, ptype, required))
            else:
                params.append(('queryobj', pname, ptype, False))
        for p in paths:
            endpoints.append(dict(verb=verb, path=norm_path(base + '/' + p), ret=ret, name=mname,
                                  params=params, controller=cname, file=f))

# ------------------------------------------------------------------ what the kit already wraps
HELPERS = {'path': ['accounts', '{}'], 'base': ['providers', '{}'], 'course': ['providers', '{}', 'courses', '{}'],
           'application': ['providers', '{}', 'applications', '{}'],
           'conversation': ['providers', '{}', 'conversations', '{}']}
kit, kit_types, kit_unknown_enums = set(), set(), set()
for f in glob.glob(KIT + '/**/*.swift', recursive=True):
    if f.startswith(OUT):
        continue
    s = open(f, encoding='utf-8').read()
    kit_types |= set(re.findall(r'(?:struct|enum|class|actor|protocol)\s+(\w+)', s))
    kit_unknown_enums |= set(re.findall(r'enum\s+(\w+)\s*:\s*String\s*,\s*UnknownCaseCodable', s))
    for mm in re.finditer(r'Endpoint(?:<[^>]*>)?\(\s*\.(get|post|put|delete)\s*,\s*(?:\[([^\]]*)\]|(\w+)\(([^)]*)\))', s):
        if mm.group(3):
            h = HELPERS.get(mm.group(3))
            if not h:
                continue
            args = [a.strip() for a in mm.group(4).split(',')][h.count('{}'):]
            parts = h + [a[1:-1] if a.startswith('"') else '{}' for a in args if a]
        else:
            parts = [seg.strip()[1:-1] if re.fullmatch(r'"[^"\\]*"', seg.strip()) else '{}'
                     for seg in split_top(mm.group(2)) if seg.strip()]
        kit.add((mm.group(1).upper(), '/'.join(parts)))

missing = [e for e in endpoints
           if (e['verb'], re.sub(r'\{[^}]+\}', '{}', e['path'])) not in kit
           and not any(re.search(p, e['path']) for p in SKIP_PATHS)]

# ------------------------------------------------------------------ type mapping
used = {}  # qual -> JType


def use(t):
    if t.qual not in used:
        used[t.qual] = t
        if t.kind == 'record':
            for _, ft, _ in t.fields:
                swift_type(ft, t.path, t.outer or t.name)
    return t


def swift_type(t, path, outer_top):
    t = t.strip()
    m = re.match(r'(?:List|Set|Collection|SortedSet)<(.+)>$', t)
    if m:
        return ['[', swift_type(m.group(1), path, outer_top), ']']
    m = re.match(r'(?:Map|SortedMap|LinkedHashMap)<([^,]+),(.+)>$', t)
    if m:
        return ['[String: ', swift_type(m.group(2), path, outer_top), ']']
    m = re.match(r'Optional<(.+)>$', t)
    if m:
        return swift_type(m.group(1), path, outer_top)
    m = re.match(r'PageResponse<(.+)>$', t)
    if m:
        return ['PagedResponse<', swift_type(m.group(1), path, outer_top), '>']
    # A nested type of this file wins over the built-in name (DuesStudentsResponse.Period is not java.time.Period).
    pkg = file_ctx[path][0]
    if t in SIMPLE and not (outer_top and f'{pkg}.{outer_top}.{t}' in types):
        return SIMPLE[t]
    jt = resolve(t, path, outer_top)
    return use(jt) if jt else 'JSONValue'


def render(st):
    if isinstance(st, list):
        return ''.join(render(x) for x in st)
    if isinstance(st, JType):
        return st.swift
    return st


def ret_type(e):
    r = e['ret']
    m = re.match(r'ResponseEntity<(.+)>$', r)
    if m:
        r = m.group(1)
    if r in ('void', 'Void', '?'):
        return 'EmptyResponse'
    if r in ('byte[]', 'Resource', 'StreamingResponseBody', 'String'):
        return 'DownloadedFile'
    m = re.match(r'PageResponse<(.+)>$', r)
    if m:
        return ['PagedResponse<', swift_type(m.group(1), e['file'], None), '>']
    return swift_type(r, e['file'], None)


for e in missing:
    e['swift_ret'] = ret_type(e)
    e['ptypes'] = [swift_type(t, e['file'], None) if k != 'file' else 'UploadFile' for k, n, t, r in e['params']]

# Swift names: the Java name, unless it clashes with another generated type or a hand-written kit type.
names = defaultdict(list)
for t in used.values():
    names[t.name].append(t)
for name, ts in names.items():
    for t in ts:
        if t.kind == 'enum' and name in kit_unknown_enums and len(ts) == 1:
            t.swift, t.reuse = name, True
            continue
        t.reuse = False
        if t.outer:
            t.swift = t.outer + name   # nested Java types keep their outer type in the name
        elif len(ts) == 1:
            t.swift = 'API' + name if name in kit_types else name
        elif t.outer:
            t.swift = t.outer + name
        else:
            t.swift = t.pkg.split('.')[-1].capitalize() + name
for t in used.values():
    if t.swift in kit_types and not t.reuse:
        t.swift = 'API' + t.swift


def camel(name):
    parts = name.lower().split('_')
    s = parts[0] + ''.join(p.capitalize() for p in parts[1:])
    if s[0].isdigit():
        s = 'v' + s
    return ident(s)


def ident(name):
    return '`' + name + '`' if name in SWIFT_KEYWORDS else name


def is_required(fname, ftype, ann):
    return ftype in PRIMITIVE or bool(ann & REQUIRED_ANN) or (fname == 'id' and ftype == 'UUID')


def record_swift(t):
    has_id = any(fn == 'id' and ft == 'UUID' for fn, ft, _ in t.fields)
    lines = [f'/// `{t.qual.replace("com.kursbul.api.", "")}`',
             f'public struct {t.swift}: Codable, Sendable, Equatable' + (', Identifiable' if has_id else '') + ' {']
    inits, assigns = [], []
    for fname, ftype, ann in t.fields:
        st = render(swift_type(ftype, t.path, t.outer or t.name))
        opt = '' if is_required(fname, ftype, ann) else '?'
        lines.append(f'    public var {ident(fname)}: {st}{opt}')
        inits.append(f'{ident(fname)}: {st}{opt}' + (' = nil' if opt else ''))
        assigns.append(f'        self.{fname} = {ident(fname)}')
    lines += ['', '    public init(' + ', '.join(inits) + ') {'] + assigns + ['    }']
    unwrapped = [f for f in t.fields if 'JsonUnwrapped' in f[2]]
    if unwrapped:
        # Jackson @JsonUnwrapped: the nested record's fields sit at the top level of the JSON object.
        keyed = [f for f in t.fields if 'JsonUnwrapped' not in f[2]]
        lines += ['', '    private enum CodingKeys: String, CodingKey {']
        lines += [f'        case {ident(fn)}' for fn, _, _ in keyed] + ['    }', '']
        lines += ['    public init(from decoder: any Decoder) throws {',
                  '        let c = try decoder.container(keyedBy: CodingKeys.self)']
        for fname, ftype, ann in unwrapped:
            st = render(swift_type(ftype, t.path, t.outer or t.name))
            lines.append(f'        self.{fname} = try {st}(from: decoder)')
        for fname, ftype, ann in keyed:
            st = render(swift_type(ftype, t.path, t.outer or t.name))
            how = 'decode' if is_required(fname, ftype, ann) else 'decodeIfPresent'
            lines.append(f'        self.{fname} = try c.{how}({st}.self, forKey: .{ident(fname)})')
        lines += ['    }', '', '    public func encode(to encoder: any Encoder) throws {']
        for fname, ftype, ann in unwrapped:
            q = '' if is_required(fname, ftype, ann) else '?'
            lines.append(f'        try {fname}{q}.encode(to: encoder)')
        lines.append('        var c = encoder.container(keyedBy: CodingKeys.self)')
        for fname, ftype, ann in keyed:
            how = 'encode' if is_required(fname, ftype, ann) else 'encodeIfPresent'
            lines.append(f'        try c.{how}({ident(fname)}, forKey: .{ident(fname)})')
        lines.append('    }')
    lines.append('}')
    return '\n'.join(lines)


def enum_swift(t):
    lines = [f'/// `{t.qual.replace("com.kursbul.api.", "")}`',
             f'public enum {t.swift}: String, UnknownCaseCodable, CaseIterable {{']
    lines += [f'    case {camel(c)} = "{c}"' for c in t.constants]
    if 'UNKNOWN' not in t.constants:
        lines.append('    case unknown = "UNKNOWN"')
    lines.append('}')
    return '\n'.join(lines)


def query_value(expr, st):
    if isinstance(st, JType):
        return f'{expr}.rawValue'
    return {'String': expr, 'Int': f'String({expr})', 'Double': f'String({expr})',
            'Bool': f'({expr} ? "true" : "false")', 'Decimal': f'"\\({expr})"', 'UUID': f'{expr}.pathSegment',
            'LocalDate': f'{expr}.isoString', 'Date': f'InstantFormat.format({expr})'}.get(st, f'"\\({expr})"')


def query_lines(var, st, qname, optional):
    if isinstance(st, list) and st[0] == '[':
        src = f'{var} ?? []' if optional else var
        return [f'        for value in {src} {{ query.append(QueryItem("{qname}", {query_value("value", st[1])})) }}']
    if optional:
        return [f'        if let value = {var} {{ query.append(QueryItem("{qname}", {query_value("value", st)})) }}']
    return [f'        query.append(QueryItem("{qname}", {query_value(var, st)}))']


query_objects = {}


def endpoint_swift(e, used_names):
    name = e['name']
    i = 2
    while name in used_names:
        name, i = f'{e["name"]}{i}', i + 1
    used_names.add(name)
    args, query, body, path_vars = [], [], None, {}
    for (kind, n, t, req), st in zip(e['params'], e['ptypes']):
        if kind == 'path':
            args.append(f'{ident(n)}: {render(st)}')
            path_vars[n] = {'UUID': f'{n}.pathSegment', 'Int': f'String({n})'}.get(st, n)
    for (kind, n, t, req), st in zip(e['params'], e['ptypes']):
        if kind == 'body':
            args.append(f'_ body: {render(st)}')
            body = 'RequestBody(body)'
        elif kind == 'file':
            args.append('file: UploadFile')
            body = f'RequestBody.multipart(field: "{n}", file: file)'
        elif kind == 'query':
            arg = ident(n) if re.fullmatch(r'[A-Za-z_]\w*', n) else camel(n)
            args.append(f'{arg}: {render(st)}' + ('' if req else '? = nil'))
            query += query_lines(arg, st, n, not req)
        elif kind == 'queryobj':
            query_objects[st.qual] = st
            all_opt = not any(is_required(fn, ft, an) for fn, ft, an in st.fields)
            args.append(f'{ident(n)}: {st.swift}' + (f' = {st.swift}()' if all_opt else ''))
            query.append(f'        query += {ident(n)}.queryItems')
    segs = []
    for seg in e['path'].split('/'):
        m = re.fullmatch(r'\{(\w+)\}', seg)
        segs.append(path_vars.get(m.group(1), m.group(1)) if m else f'"{seg}"')
    opts = (['query: query'] if query else []) + ([f'body: {body}'] if body else [])
    if any(re.search(p, e['path']) for p in PUBLIC) and (e['verb'] == 'GET' or '/events/' in e['path']):
        opts.append('requiresAuth: false')
    call = f'Endpoint(.{e["verb"].lower()}, [{", ".join(segs)}]' + ''.join(', ' + o for o in opts) + ')'
    lines = [f'    /// `{e["verb"]} /api/v1/{e["path"]}` ({e["controller"]}.{e["name"]})',
             f'    public static func {name}({", ".join(args)}) -> Endpoint<{render(e["swift_ret"])}> {{']
    if query:
        lines += ['        var query: [QueryItem] = []'] + query + [f'        return {call}']
    else:
        lines.append(f'        {call}')
    return '\n'.join(lines + ['    }'])


by_ctrl = defaultdict(list)
for e in missing:
    by_ctrl[e['controller']].append(e)
endpoint_text = []
for ctrl in sorted(by_ctrl):
    names_used = set()
    body = '\n\n'.join(endpoint_swift(e, names_used) for e in by_ctrl[ctrl])
    endpoint_text.append(f'public enum {ctrl.replace("Controller", "")}Endpoints {{\n{body}\n}}')

qo_text = []
for t in sorted(query_objects.values(), key=lambda t: t.swift):
    lines = [f'extension {t.swift} {{', '    /// The fields as query items (lists repeated, empty values left out).',
             '    public var queryItems: [QueryItem] {', '        var query: [QueryItem] = []']
    for fname, ftype, ann in t.fields:
        lines += query_lines(ident(fname), swift_type(ftype, t.path, t.outer or t.name), fname,
                             not is_required(fname, ftype, ann))
    qo_text.append('\n'.join(lines + ['        return query', '    }', '}']))

HEADER = ('// Generated by tools/generate-api.py from kursbul-api. Do not edit: change the generator or the API and run it again.\n'
          'import Foundation\n\n')
os.makedirs(OUT, exist_ok=True)
records = sorted((t for t in used.values() if t.kind == 'record'), key=lambda t: t.swift)
enum_list = sorted((t for t in used.values() if t.kind == 'enum' and not t.reuse), key=lambda t: t.swift)
with open(os.path.join(OUT, 'APIModels.swift'), 'w') as f:
    f.write(HEADER + '\n\n'.join([record_swift(t) for t in records] + qo_text) + '\n')
with open(os.path.join(OUT, 'APIEnums.swift'), 'w') as f:
    f.write(HEADER + '\n\n'.join(enum_swift(t) for t in enum_list) + '\n')
with open(os.path.join(OUT, 'APIEndpoints.swift'), 'w') as f:
    f.write(HEADER + '\n\n'.join(endpoint_text) + '\n')

unresolved = sorted({ft for t in records for _, ft, _ in t.fields
                     if render(swift_type(ft, t.path, t.outer or t.name)) == 'JSONValue' and ft not in ('Object', 'JsonNode')})
print(f'{len(missing)} endpoints, {len(records)} records, {len(enum_list)} enums '
      f'(reused: {sorted(t.swift for t in used.values() if t.reuse)})')
renamed = sorted(f'{t.qual.replace("com.kursbul.api.", "")} -> {t.swift}' for t in used.values() if t.swift != t.name)
if renamed:
    print('renamed:', *renamed, sep='\n  ')
if unresolved:
    print('UNRESOLVED (became JSONValue):', unresolved)
