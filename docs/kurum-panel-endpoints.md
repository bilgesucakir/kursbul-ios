# Kurum panel: every endpoint and where the iOS app binds it

Source: `kursbul-vue-ui/src/api/*.ts` (what the web calls) and `kursbul-api/docs/*` (the contract).
All paths start with `/api/v1`. `{p}` is the provider id, `{c}` a course id. No `/me` addresses are used.
Role: OWNER and STAFF may do everything below unless the row says owner only.

Status column: **done** = bound and tested, **list** = only the list is bound, **built** = screen built and compiled on 2026-12-13 but not run against the API, **todo** = not built yet. The calls marked built go through the generated layer (`KursbulKit/Sources/KursbulKit/Generated/`, `tools/generate-api.py`).

## Provider (doc 15)

| Method and path | Use | iOS |
|---|---|---|
| GET `/accounts/{a}/provider` | which provider the account manages | done (overview) |
| GET `/providers/{p}` | provider info | done (Kurum bilgileri) |
| GET `/providers/{p}/service-areas` | service areas | done |
| GET `/providers/{p}/locations` | locations | done (Konumlar) |
| GET `/providers/{p}/members`, `/invitations` (owner only) | team | done (Ekip) |
| GET `/providers/{p}/membership` | plan | done (Üyelik) |
| POST/PUT provider, logo, locations CRUD, transit stops, location photos, team invite, role change, remove, leave, revoke, accept invitation, DELETE provider (with `deletion-code`) | writes | built 2026-12-13, not run |
| PUT `/providers/{p}/service-areas` | edit service areas (owner and staff) | built 2026-12-13, not run |
| PUT/DELETE `/providers/{p}/cover` | cover photo | removed from the API 2026-12-13 (owner decision); never built |

## Courses (doc 16)

| Method and path | Use | iOS |
|---|---|---|
| GET `/providers/{p}/courses/counts` | tab numbers | done |
| GET `/providers/{p}/courses?status&sort&page&size` | list | done |
| GET `/providers/{p}/courses/{c}` | course detail | done (course detail) |
| POST `/providers/{p}/courses/{c}/publish` | DRAFT to PUBLISHED | done |
| POST `.../unpublish` | back to DRAFT | done |
| POST `.../archive` | archive | done |
| POST `.../duplicate` | copy as a draft | done |
| PUT `.../accepting-applications` body `{accepting, version}` | open or close applications | done |
| DELETE `/providers/{p}/courses/{c}` | delete (409 `COURSE_HAS_APPLICATIONS`) | done |
| POST `/providers/{p}/courses` and PUT `.../{c}` | create and edit (full `CourseRequest`, `version`) | built 2026-12-13, not run |
| PUT/POST/DELETE `.../{c}/images` | course photos | not used in the app (owner 2026-12-27) |

## Applications (doc 19)

| Method and path | Use | iOS |
|---|---|---|
| GET `/providers/{p}/applications?status&unseen&sort&page&size` | list | done |
| GET `/providers/{p}/courses/{c}/applications` | list for one course | done (course detail) |
| GET `/providers/{p}/applications/{id}` | detail; marks it seen; health data decrypted | done |
| POST `.../{id}/review` `{version}` | SUBMITTED to IN_REVIEW | done |
| POST `.../{id}/tryout-invitation` `{version, tryoutAt, tryoutPlace, tryoutNotes?}` | invite to tryout | done |
| POST `.../{id}/accept` `{version}` | accept | done |
| POST `.../{id}/reject` `{version, reason?, note?}` | reject | done |
| POST `.../{id}/remove` `{version, note?}` | remove an accepted member | done |

Rules (web `applications/status.ts`): review only from SUBMITTED; tryout from SUBMITTED or IN_REVIEW when the course has tryouts; accept from SUBMITTED or IN_REVIEW when no tryouts, or from TRYOUT_PENDING; reject from SUBMITTED, IN_REVIEW or TRYOUT_PENDING; remove only from ACCEPTED. Every action sends the `version` read; 409 `STALE_VERSION` means reload.

## Chat (doc 21)

| Method and path | Use | iOS |
|---|---|---|
| GET `/providers/{p}/conversations?sort&page&size` | list | done |
| GET `/providers/{p}/conversations/{id}` | one thread | done |
| GET `.../{id}/messages?before&after&size` | messages, oldest first inside a page | done |
| POST `.../{id}/messages` `{body, courseId?}` | send (max 2000 characters) | done |
| POST `.../{id}/read` | mark read for the whole kurum | done |
| POST `.../{id}/block`, `/unblock` | block the user | done |
| POST `/providers/{p}/applications/{id}/conversation` `{body}` | start a thread from an application | done |
| POST `/accounts/{a}/reports` | report a message | built 2026-12-13, not run: long-press an incoming message in the panel thread (step lines are not reportable) |

## Stats (doc 22)

| GET `/providers/{p}/stats/funnel`, `/applications`, `/who-applies`, `/demand` | done |
|---|---|

## Course space, joins, members (docs 20 and 31)

| Method and path | iOS |
|---|---|
| GET/POST/PUT/DELETE `/providers/{p}/courses/{c}/announcements` | built 2026-12-13, not run |
| GET/POST/PUT/DELETE `/providers/{p}/courses/{c}/events` | built 2026-12-13, not run |
| GET `/providers/{p}/courses/{c}/members` | built 2026-12-13, not run |
| GET/PUT `.../{c}/join-code`, POST `.../join-code/renew` | built 2026-12-13, not run |
| GET `/providers/{p}/course-joins`, `/count`; POST `.../{id}/accept`, `/reject` | built 2026-12-13, not run |

## Club management (docs 30, 32, 33, 34): students, attendance, dues, equipment

| Area | Endpoints | iOS |
|---|---|---|
| Students | GET list, `/counts`, `/{id}`, `/{id}/attendance`; POST create, `/{id}/status`, `/{id}/enrolments`, `/{id}/enrolments/{e}/end`; PUT `/{id}`, `/{id}/enrolments/{e}`; DELETE `/{id}` | built 2026-12-13, not run |
| Attendance | under `/providers/{p}/courses/{c}/attendance`: GET list, `/summary`, `/roster`, `/{s}`; POST; PUT `/{s}`; DELETE `/{s}` | built 2026-12-13, not run |
| Dues | `/providers/{p}/dues/status`, `/dues/totals`; under `/courses/{c}/dues`: GET, POST, `/bulk`, `/multi-period`, `/{d}`, PUT `/{d}`, POST `/{d}/cancel` | built 2026-12-13, not run, except `/multi-period` (wrapped, no screen) |
| Equipment | `/providers/{p}/equipment`: GET, POST, `/{i}` GET PUT DELETE, `/{i}/increase`, `/adjustments`, `/history`, `/loans`, `/loans/course`, `/loans/{l}/return`, `/overdue`, import check and confirm, `/students/{s}/equipment` | built 2026-12-13, not run |

These club-management areas are a large separate slice. They are not part of the nine Kurum Paneli pages that exist on iOS today.
