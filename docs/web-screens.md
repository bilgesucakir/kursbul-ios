# Web UI screens and their components

Source: `kursbul-vue-ui` (`src/router/index.ts`, `src/views/**`). Use it as the checklist for the iOS screens.

## Counts

| What | Number |
|---|---|
| View files in `src/views` | 84 |
| Not a screen of their own: `AccountShellView`, `CourseShellView` (frames with tabs/menu), `CoursePlaceholderTab` (not routed), `DesignView` (dev only, `/design`) | 4 |
| **Distinct rendered screens (production)** | **80** |
| Route records (incl. 4 redirects, tabs, catch-all) | about 88 |
| Legal pages (one `LegalView`, 5 texts x tr/en = 10 addresses) | 10 addresses, 1 screen |

Screens by area: auth 8, public site and user side 21 (incl. account 7, legal, 404), admin 19, provider panel 32.
Frames (layouts): `public`, `auth`, `panel`, `admin`.

Components marked **(common)** appear on most screens and are left out of the lists below: `ErrorState`, `SkeletonRows`, `EmptyState`, `PageMessage`, `PagerNav`, `NoticeBar`, `PageHeader`, `FormField`, `BackLink`, `ConfirmDialog`, `StatusText`, `AppIcon`.

## Auth (layout `auth`)

| Screen | Route | Components |
|---|---|---|
| Login | `/login` | SocialButtons (Google, Apple) |
| Register | `/register` | AccountTypeSelect, BirthDateSelect, ConsentCheckboxes |
| Forgot password | `/forgot-password` | - |
| Social sign-up | `/social-signup` | AccountTypeSelect, BirthDateSelect, ConsentCheckboxes |
| Two-factor login | `/login/two-factor` | - |
| Verify email | `/verify-email` | - |
| Legal text | 10 legal addresses | LegalText |
| Not found | catch-all | - |

## Public site and user side (layout `public`)

| Screen | Route | Components |
|---|---|---|
| Home | `/` | - |
| Course search | `/courses` | SearchFilterPanel, ActiveFilters, CourseRow |
| Course detail | `/courses/:id` | PriceText, SaveButton, VenueMap, MessageEntry, ReportLink |
| Apply to course | `/courses/:id/apply` | BirthDateSelect, ConsentBox |
| Provider page | `/providers/:id` | CourseRow, VenueMap, SocialIcon, MessageEntry, ReportLink |
| Saved | `/saved` | CourseRow |
| My applications | `/applications` | FilterBar |
| Application detail | `/applications/:id` | ApplicationAnswers, ApplicationOutcome, ApplicationTimeline, MessageEntry |
| My courses | `/my-courses` | - |
| Join course (code) | `/my-courses/join` | BirthDateSelect, ConsentBox |
| Course space | `/my-courses/:courseId` | MessageEntry, NavLink |
| Notifications | `/notifications` (also `/panel/notifications`) | NavLink |
| Messages | `/messages`, `/messages/:id` (also `/panel/messages*`) | ConversationList, MessageThread, MessageComposer, ReportDialog |
| New message | `/messages/new` | - |

### Account (`/account/*`, frame: AccountShellView with AccountMenu)

| Screen | Route | Components |
|---|---|---|
| Profile | `/account` | - |
| Notifications settings | `/account/notifications` | - |
| Interests | `/account/interests` | - |
| Security | `/account/security` | EmailChangeForm, PasswordForm, SessionList |
| Logins (linked sign-ins) | `/account/logins` | LinkGoogleButton, LinkAppleButton |
| My data | `/account/data` | DeleteAccountSection |
| Blocked | `/account/blocked` | - |

## Provider panel (layout `panel`, PROVIDER_MANAGER)

| Screen | Route | Components |
|---|---|---|
| Overview | `/panel` | - |
| New provider | `/panel/new` | - |
| Courses | `/panel/courses` | FilterBar |
| Course (frame with tabs) | `/panel/courses/new`, `/panel/courses/:id` | TabNav |
| - Info tab | `` | BranchPicker |
| - Schedule tab | `schedule` | ScheduleEditor, DiscountSection, DateRangeField |
| - Applications tab | `applications` | ApplicationList |
| - Members tab | `members` | CourseStudentsSection, JoinCodeSection, PendingJoinsSection |
| - Attendance list | `attendance` | AttendanceExport, AttendancePlanNotice, DateRangeField |
| - Attendance form | `attendance/new`, `attendance/:sessionId` | AttendanceRoster, DateField, TimeField |
| - Dues list | `dues` | DuesQuickForm, DuesMultiForm, DuesPeriodPicker, ExportForm |
| - Dues record | `dues/:duesId` | DuesFields, DuesPlanNotice |
| - Space tab | `space` | AnnouncementForm, EventForm |
| Students | `/panel/students` | FilterBar, AttendanceExportAll, StudentPlanNotice |
| New student | `/panel/students/new` | StudentFormFields, StudentCoursePicker |
| Student | `/panel/students/:id` | StudentFormFields, StudentEnrolments, StudentAttendance, StudentDues, StudentEquipment |
| Dues | `/panel/dues` | FilterBar, DateRangeField, ExportForm |
| Applications | `/panel/applications` | ApplicationList |
| Application detail | `/panel/applications/:id` | ApplicationAnswers, ApplicationOutcome, ApplicationTimeline, ProviderMessageDialog, DateField, TimeField |
| Stats | `/panel/stats` | BarChart, BarList, FunnelBars |
| Provider info | `/panel/provider` | ImageUpload, ServiceAreasSection, WorkingHoursPicker |
| Locations | `/panel/provider/locations` | LocationForm |
| Team | `/panel/provider/team` | - |
| Membership | `/panel/provider/membership` | - |
| Settings | `/panel/provider/settings` | ReauthDialog |
| Equipment list | `/panel/equipment` | ExportForm, EquipmentPlanNotice |
| Equipment new | `/panel/equipment/new` | - |
| Equipment import | `/panel/equipment/import` | FilePicker, ImportPreview |
| Equipment overdue | `/panel/equipment/overdue` | - |
| Equipment item | `/panel/equipment/:itemId` | - |
| Equipment increase | `/panel/equipment/:itemId/increase` | - |
| Equipment adjust | `/panel/equipment/:itemId/adjust` | ChoiceGroup |
| Equipment give | `/panel/equipment/:itemId/give` | ChoiceGroup, GiveStudents, DateField |
| Equipment return | `/panel/equipment/:itemId/loans/:loanId/return` | ChoiceGroup, DateField |

## Admin (layout `admin`, ADMIN, web only)

| Screen | Route | Components |
|---|---|---|
| Overview | `/admin` | DataTable |
| Two-factor | `/admin/two-factor` | - |
| Reports / report | `/admin/reports`, `/admin/reports/:id` | DataTable, ReportStatusPill, AdminActionDialog, NoteField |
| Activity | `/admin/activity` | DataTable, DateRangeField |
| Accounts / account | `/admin/accounts`, `/admin/accounts/:id` | DataTable, AccountEditForm, AdminActionDialog |
| Providers / provider | `/admin/providers`, `/admin/providers/:id` | DataTable, ProviderEditForm, LocationEditForm, AdminTransitStops, NoteField, AdminActionDialog |
| Courses / course | `/admin/courses`, `/admin/courses/:id` | DataTable, NoteField, AdminActionDialog |
| Applications / application | `/admin/applications`, `/admin/applications/:id` | DataTable, DateRangeField |
| Images | `/admin/images` | AdminActionDialog |
| Memberships | `/admin/memberships` | DataTable |
| Branches | `/admin/branches` | DataTable, PromoteBranchForm |
| Promotions / new / edit | `/admin/promotions`, `/admin/promotions/new`, `/admin/promotions/:id` | DataTable, DateField, TimeField |

## Shared building blocks

UI kit (`components/ui`): AppIcon, BackLink, CalendarMonth, ConfirmDialog, DateField, DateRangeField, EmptyState, ErrorState, FilePicker, FormField, NavLink, PageMessage, PagerNav, SkeletonRows, StatusText, TabNav, TimeField.
Frames: SiteHeader, LanguageSwitch, LegalInline, PublicLayout, PanelLayout, AuthLayout, AdminLayout.
