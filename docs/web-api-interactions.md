# Web screens and the API calls behind them

How to read: each screen of `kursbul-vue-ui` (see `web-screens.md`) with every endpoint of `kursbul-api` it reaches, directly or through the components, composables and stores it uses. Calls are taken from the web `src/api/*.ts` modules (one object per API area) and from the screen's imports; every endpoint was checked against the controllers of `kursbul-api` (`src/main/java/com/kursbul/api/controller/**`). Error codes and field rules are in the API docs (`kursbul-api/docs/13`-`34`).

## 1. Summary

2026-12-13: the cover photo calls (`uploadCover`, `deleteCover`, PUT and DELETE `/providers/{providerId}/cover`) are removed from the web and the API (owner decision) and taken out of this list; the counts below are from before.

| What | Number |
|---|---|
| Endpoint calls defined in the web API layer | 251 |
| of them admin / admin two-factor (web only) | 46 |
| of them for the iOS scope (user side + panel + auth + reference) | 205 |
| Backend controllers | 63 (about 280 mappings, about 35 not used by the web yet, see section 9) |
| Screens that call the API | 78 of 84 view files |

Conventions of every call:

- Base URL `https://api.kursbul.app` (prod), `Authorization: Bearer <access token>` except on the public ones (login, register, password reset, social sign-in, reference data, legal versions, public search / course / provider pages).
- Ids come from the caller in the path (`/accounts/{accountId}/...`, `/providers/{providerId}/...`), never a `/me` address. The account id comes from the session; the provider id from `GET /accounts/{accountId}/provider`.
- Lists are paged (`page` 0-based, `size`, answer `{content, totalElements, ...}`); the saved-courses call takes a 1-based page in the web and converts it.
- Provider-side writes on applications send the `version` they read (409 `STALE_VERSION` if someone else changed it).
- Errors: `{code, message}`; 401 triggers one shared refresh, then one retry; 429 and 503 carry `Retry-After`.
- File downloads (`.xlsx`, data export) come as a blob; on iOS: temporary file + share sheet.

## 2. Calls that run outside a single screen

Session and layout calls: not owned by one view.

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `authApi.login` | POST | `/auth/login` | Login (auth) |
| `twoFactorApi.verify` | POST | `/auth/2fa/verify` | The second step of sign-in: the challenge token and a 6-digit code or a recovery code. |
| `authApi.refresh` | POST | `/auth/refresh` | Refresh (auth) |
| `authApi.logout` | POST | `/auth/logout` | Logout (auth) |

Layouts, header and app shell (`PublicLayout`, `PanelLayout`, `AdminLayout`, `SiteHeader`, `App.vue`):

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `notificationApi.unreadCount` | GET | `/accounts/{accountId}/notifications/unread-count` | Unread count (notification) |
| `providerApplicationApi.list` | GET | `/providers/{providerId}/applications?…` | `unseen: true` with `size: 1` is the menu count (`totalElements`). |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `legalApi.versions` | GET | `/legal/versions` | Public: the current version and page address of every legal text. |

## 3. Auth and entry (layout `auth`)

### Forgot Password

Route `/forgot-password`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `authApi.requestPasswordReset` | POST | `/auth/password-reset/request` | Request password reset (auth) |
| `authApi.confirmPasswordReset` | POST | `/auth/password-reset/confirm` | Confirm password reset (auth) |

### Legal

Route `/yasal/*`, `/en/legal/*`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `legalApi.versions` | GET | `/legal/versions` | Public: the current version and page address of every legal text. |

### Login

Route `/login`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `authApi.login` | POST | `/auth/login` | Login (auth) |
| `authApi.apple` | POST | `/auth/apple` | Apple (auth) |
| `authApi.google` | POST | `/auth/google` | Google (auth) |

### Register

Route `/register`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `authApi.register` | POST | `/auth/register` | Register (auth) |

### Social Signup

Route `/social-signup`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `authApi.socialComplete` | POST | `/auth/social/complete` | Social complete (auth) |

### Two Factor Login

Route `/login/two-factor`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `twoFactorApi.verify` | POST | `/auth/2fa/verify` | The second step of sign-in: the challenge token and a 6-digit code or a recovery code. |

### Verify Email

Route `/verify-email`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `accountApi.confirmEmail` | POST | `/accounts/{accountId}/email-verification/confirm` | Confirm email (account) |
| `accountApi.resendEmailCode` | POST | `/accounts/{accountId}/email-verification/resend` | Resend email code (account) |


## 4. Public site and user side

### Home

Route `/`

_No API call of its own._

### Apply

Route `/courses/:id/apply`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `legalApi.versions` | GET | `/legal/versions` | Public: the current version and page address of every legal text. |
| `searchApi.course` | GET | `/courses/{courseId}/public` | 404 COURSE_NOT_FOUND for anything that is not public. |
| `accountApi.get` | GET | `/accounts/{accountId}` | Get (account) |
| `searchApi.applyStart` | POST | `/courses/{courseId}/events/apply-start` | Counts one tap on "Başvur" (anonymous, 204, no body). |
| `applicationApi.submit` | POST | `/accounts/{accountId}/applications` | 201 the new application. |

### My Application

Route `/applications/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `applicationApi.get` | GET | `/accounts/{accountId}/applications/{applicationId}` | The tryout details are in the answer only while TRYOUT_PENDING. |
| `applicationApi.withdraw` | POST | `/accounts/{accountId}/applications/{applicationId}/withdraw` | Only from SUBMITTED, IN_REVIEW, TRYOUT_PENDING (else 409 INVALID_STATUS_TRANSITION). |
| `applicationApi.leave` | POST | `/accounts/{accountId}/applications/{applicationId}/leave` | Only from ACCEPTED. |
| `applicationApi.withdrawHealthConsent` | DELETE | `/accounts/{accountId}/applications/{applicationId}/health-consent` | 204. Deletes the health answers; the application stays. |
| `searchApi.course` | GET | `/courses/{courseId}/public` | 404 COURSE_NOT_FOUND for anything that is not public. |
| `accountApi.savedCourseIds` | GET | `/accounts/{accountId}/saved-courses/ids` | Saved courses , self only. |
| `accountApi.saveCourse` | PUT | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent. 409 SAVED_COURSES_LIMIT after 500; 404 COURSE_NOT_FOUND for a course that is not public. |
| `accountApi.unsaveCourse` | DELETE | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent (also for a course that was not saved). |

### My Applications

Route `/applications`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `applicationApi.list` | GET | `/accounts/{accountId}/applications?…` | Newest first, every status. |
| `applicationApi.get` | GET | `/accounts/{accountId}/applications/{applicationId}` | The tryout details are in the answer only while TRYOUT_PENDING. |

### Messages

Route `/messages`, `/messages/:id`, `/panel/messages`, `/panel/messages/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `userChatApi.list` | GET | `/accounts/{accountId}/conversations?…` | List (userChat) |
| `userChatApi.get` | GET | `/accounts/{accountId}/conversations/{id}` | Get (userChat) |
| `userChatApi.messages` | GET | `/accounts/{accountId}/conversations/{id}/messages?…` | Messages (userChat) |
| `userChatApi.send` | POST | `/accounts/{accountId}/conversations/{id}/messages` | Send (userChat) |
| `userChatApi.markRead` | POST | `/accounts/{accountId}/conversations/{id}/read` | Mark read (userChat) |
| `userChatApi.block` | POST | `/accounts/{accountId}/conversations/{id}/block` | Block (userChat) |
| `userChatApi.unblock` | POST | `/accounts/{accountId}/conversations/{id}/unblock` | Unblock (userChat) |
| `providerChatApi.list` | GET | `/providers/{providerId}/conversations?…` | List (providerChat) |
| `providerChatApi.get` | GET | `/providers/{providerId}/conversations/{id}` | Get (providerChat) |
| `providerChatApi.messages` | GET | `/providers/{providerId}/conversations/{id}/messages?…` | Messages (providerChat) |
| `providerChatApi.send` | POST | `/providers/{providerId}/conversations/{id}/messages` | Send (providerChat) |
| `providerChatApi.markRead` | POST | `/providers/{providerId}/conversations/{id}/read` | Mark read (providerChat) |
| `providerChatApi.block` | POST | `/providers/{providerId}/conversations/{id}/block` | Block (providerChat) |
| `providerChatApi.unblock` | POST | `/providers/{providerId}/conversations/{id}/unblock` | Unblock (providerChat) |
| `reportApi.create` | POST | `/accounts/{accountId}/reports` | Create (report) |
| `notificationApi.unreadCount` | GET | `/accounts/{accountId}/notifications/unread-count` | Unread count (notification) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### New Message

Route `/messages/new`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `searchApi.provider` | GET | `/providers/{providerId}/public` | 404 PROVIDER_NOT_FOUND for a provider that is not public. |
| `searchApi.course` | GET | `/courses/{courseId}/public` | 404 COURSE_NOT_FOUND for anything that is not public. |
| `userChatApi.start` | POST | `/accounts/{accountId}/conversations` | 201 a new thread, 200 the existing one reused; either way `body` is sent as a message. |

### Join Course

Route `/my-courses/join`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `legalApi.versions` | GET | `/legal/versions` | Public: the current version and page address of every legal text. |
| `courseJoinUserApi.lookup` | POST | `/accounts/{accountId}/course-joins/lookup` | 404 JOIN_CODE_NOT_FOUND is the one answer for every wrong, off, expired or unusable code. |
| `accountApi.get` | GET | `/accounts/{accountId}` | Get (account) |
| `courseJoinUserApi.create` | POST | `/accounts/{accountId}/course-joins` | Create (courseJoinUser) |

### My Course Space

Route `/my-courses/:courseId`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `spaceMemberApi.myCourses` | GET | `/accounts/{accountId}/courses?…` | My courses (spaceMember) |
| `spaceMemberApi.markAnnouncementRead` | POST | `/accounts/{accountId}/courses/{courseId}/announcements/{id}/read` | Lists never mark; this marks one as read (204, idempotent). |
| `spaceMemberApi.markEventRead` | POST | `/accounts/{accountId}/courses/{courseId}/events/{id}/read` | Mark event read (spaceMember) |
| `spaceMemberApi.announcements` | GET | `/accounts/{accountId}/courses/{courseId}/announcements?…` | Announcements (spaceMember) |
| `spaceMemberApi.events` | GET | `/accounts/{accountId}/courses/{courseId}/events?…` | Events (spaceMember) |
| `applicationApi.leave` | POST | `/accounts/{accountId}/applications/{applicationId}/leave` | Only from ACCEPTED. |
| `searchApi.course` | GET | `/courses/{courseId}/public` | 404 COURSE_NOT_FOUND for anything that is not public. |
| `accountApi.savedCourseIds` | GET | `/accounts/{accountId}/saved-courses/ids` | Saved courses , self only. |
| `accountApi.saveCourse` | PUT | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent. 409 SAVED_COURSES_LIMIT after 500; 404 COURSE_NOT_FOUND for a course that is not public. |
| `accountApi.unsaveCourse` | DELETE | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent (also for a course that was not saved). |

### My Courses

Route `/my-courses`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `accountApi.get` | GET | `/accounts/{accountId}` | Get (account) |
| `spaceMemberApi.myCourses` | GET | `/accounts/{accountId}/courses?…` | My courses (spaceMember) |
| `courseJoinUserApi.list` | GET | `/accounts/{accountId}/course-joins?…` | List (courseJoinUser) |
| `spaceMemberApi.upcomingEvents` | GET | `/accounts/{accountId}/events?…` | Upcoming events of every course the account is in, soonest first, each with its course name. |
| `courseJoinUserApi.withdraw` | POST | `/accounts/{accountId}/course-joins/{joinId}/withdraw` | 409 JOIN_NOT_PENDING when it was answered meanwhile. |

### Notifications

Route `/notifications`, `/panel/notifications`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `notificationApi.list` | GET | `/accounts/{accountId}/notifications?…` | List (notification) |
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `spaceMemberApi.myCourses` | GET | `/accounts/{accountId}/courses?…` | My courses (spaceMember) |
| `notificationApi.markRead` | POST | `/accounts/{accountId}/notifications/{id}/read` | Mark read (notification) |
| `notificationApi.markAllRead` | POST | `/accounts/{accountId}/notifications/read-all` | Mark all read (notification) |
| `notificationApi.unreadCount` | GET | `/accounts/{accountId}/notifications/unread-count` | Unread count (notification) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Course

Route `/courses/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `searchApi.course` | GET | `/courses/{courseId}/public` | 404 COURSE_NOT_FOUND for anything that is not public. |
| `searchApi.contactTap` | POST | `/courses/{courseId}/events/contact-tap` | Counts one tap on a contact detail (anonymous, 204). |
| `accountApi.savedCourseIds` | GET | `/accounts/{accountId}/saved-courses/ids` | Saved courses , self only. |
| `accountApi.saveCourse` | PUT | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent. 409 SAVED_COURSES_LIMIT after 500; 404 COURSE_NOT_FOUND for a course that is not public. |
| `accountApi.unsaveCourse` | DELETE | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent (also for a course that was not saved). |
| `reportApi.create` | POST | `/accounts/{accountId}/reports` | Create (report) |

### Courses

Route `/courses`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `referenceApi.cities` | GET | `/reference/cities` | The 81 cities in Turkish alphabetical order (the API sends them in plate-code order). |
| `referenceApi.districts` | GET | `/reference/cities/{cityId}/districts` | Districts (reference) |
| `referenceApi.neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | Neighborhoods (reference) |
| `searchApi.courses` | GET | `/courses/search?…` | `page` is 1-based, as the address shows it; the API counts from 0. |
| `accountApi.get` | GET | `/accounts/{accountId}` | Get (account) |
| `accountApi.savedCourseIds` | GET | `/accounts/{accountId}/saved-courses/ids` | Saved courses , self only. |
| `accountApi.saveCourse` | PUT | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent. 409 SAVED_COURSES_LIMIT after 500; 404 COURSE_NOT_FOUND for a course that is not public. |
| `accountApi.unsaveCourse` | DELETE | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent (also for a course that was not saved). |
| `referenceApi.branches` | GET | `/reference/branches?type={type}` | The branches of one course type with their sub-branches , in Turkish name order. |
| `searchApi.clusters` | GET | `/courses/map/clusters?…` | Count bubbles for a wide view (any size of area; none means everywhere): counts and places only, no course names. |
| `searchApi.map` | GET | `/courses/map?…` | The same filters (without place and sort) and the visible area. |

### Provider

Route `/providers/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `searchApi.provider` | GET | `/providers/{providerId}/public` | 404 PROVIDER_NOT_FOUND for a provider that is not public. |
| `searchApi.course` | GET | `/courses/{courseId}/public` | 404 COURSE_NOT_FOUND for anything that is not public. |
| `accountApi.savedCourseIds` | GET | `/accounts/{accountId}/saved-courses/ids` | Saved courses , self only. |
| `accountApi.saveCourse` | PUT | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent. 409 SAVED_COURSES_LIMIT after 500; 404 COURSE_NOT_FOUND for a course that is not public. |
| `accountApi.unsaveCourse` | DELETE | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent (also for a course that was not saved). |
| `reportApi.create` | POST | `/accounts/{accountId}/reports` | Create (report) |

### Saved

Route `/saved`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `accountApi.savedCourses` | GET | `/accounts/{accountId}/saved-courses?page=…&size={size}` | Newest saved first. `page` is 1-based, as the address shows it. |
| `accountApi.savedCourseIds` | GET | `/accounts/{accountId}/saved-courses/ids` | Saved courses , self only. |
| `accountApi.saveCourse` | PUT | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent. 409 SAVED_COURSES_LIMIT after 500; 404 COURSE_NOT_FOUND for a course that is not public. |
| `accountApi.unsaveCourse` | DELETE | `/accounts/{accountId}/saved-courses/{courseId}` | 204, idempotent (also for a course that was not saved). |


## 5. Account

### Account Blocked

Route `/account/blocked`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `userChatApi.blocks` | GET | `/accounts/{accountId}/blocks` | The kurums this account blocked; unblock goes through the thread. |
| `userChatApi.unblock` | POST | `/accounts/{accountId}/conversations/{id}/unblock` | Unblock (userChat) |

### Account Data

Route `/account/data`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `accountApi.exportData` | GET | `/accounts/{accountId}/data-export` | "Download my data": the JSON file as a Blob (max 5 a day). |
| `accountApi.sendDeletionCode` | POST | `/accounts/{accountId}/deletion-code` | Accounts without a password only (409 PASSWORD_REAUTH_REQUIRED otherwise). |
| `accountApi.deleteAccount` | DELETE | `/accounts/{accountId}` | Delete account (account) |

### Account Interests

Route `/account/interests`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `referenceApi.branches` | GET | `/reference/branches?type={type}` | The branches of one course type with their sub-branches , in Turkish name order. |
| `accountApi.branchInterests` | GET | `/accounts/{accountId}/branch-interests` | Branch interests , USER accounts only (a manager gets 403 INTERESTS_FOR_USERS_ONLY). |
| `accountApi.setBranchInterests` | PUT | `/accounts/{accountId}/branch-interests` | Replaces the whole set (an empty list clears it; at most 20 branches, no sub-branches). |

### Account Logins

Route `/account/logins`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `accountApi.identities` | GET | `/accounts/{accountId}/identities` | Identities (account) |
| `accountApi.unlinkIdentity` | DELETE | `/accounts/{accountId}/identities/{identityId}` | Unlink identity (account) |
| `accountApi.linkApple` | POST | `/accounts/{accountId}/identities/apple` | Link apple (account) |
| `accountApi.linkGoogle` | POST | `/accounts/{accountId}/identities/google` | Link google (account) |

### Account Notifications

Route `/account/notifications`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `notificationApi.preferences` | GET | `/accounts/{accountId}/notification-preferences` | Preferences (notification) |
| `notificationApi.savePreferences` | PUT | `/accounts/{accountId}/notification-preferences` | Only the listed switches change. |

### Account Profile

Route `/account`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `accountApi.updateProfile` | PUT | `/accounts/{accountId}/profile` | Update profile (account) |

### Account Security

Route `/account/security`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `accountApi.sendEmailChangeCode` | POST | `/accounts/{accountId}/email-change/code` | Email change, step 0 (accounts without a password only): a code goes to the CURRENT address. |
| `accountApi.requestEmailChange` | POST | `/accounts/{accountId}/email-change` | Step 1: re-authenticate; a code goes to the NEW address. |
| `accountApi.confirmEmailChange` | POST | `/accounts/{accountId}/email-change/confirm` | Step 2: the code from the new address. |
| `accountApi.changePassword` | PUT | `/accounts/{accountId}/password` | 204. The API ends every session (this one too): the caller clears the session. |
| `accountApi.sessions` | GET | `/accounts/{accountId}/sessions` | Sessions (account) |
| `accountApi.endSession` | DELETE | `/accounts/{accountId}/sessions/{sessionId}` | End session (account) |
| `accountApi.revokeAllSessions` | POST | `/accounts/{accountId}/sessions/revoke-all` | Revoke all sessions (account) |

### Account Shell

Route `/account/* (frame)`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `accountApi.get` | GET | `/accounts/{accountId}` | Get (account) |


## 6. Provider panel

### Application

Route `/panel/applications/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApplicationApi.get` | GET | `/providers/{providerId}/applications/{applicationId}` | Opening marks it seen for the whole kurum (once). |
| `courseApi.get` | GET | `/providers/{providerId}/courses/{courseId}` | Get (course) |
| `providerApplicationApi.review` | POST | `/providers/{providerId}/applications/{applicationId}/review` | Every action sends the `version` read (409 STALE_VERSION when someone else changed it). |
| `providerApplicationApi.accept` | POST | `/providers/{providerId}/applications/{applicationId}/accept` | Accept (providerApplication) |
| `providerApplicationApi.tryoutInvitation` | POST | `/providers/{providerId}/applications/{applicationId}/tryout-invitation` | Tryout invitation (providerApplication) |
| `providerApplicationApi.reject` | POST | `/providers/{providerId}/applications/{applicationId}/reject` | Reject (providerApplication) |
| `providerApplicationApi.remove` | POST | `/providers/{providerId}/applications/{applicationId}/remove` | Remove (providerApplication) |
| `providerChatApi.startFromApplication` | POST | `/providers/{providerId}/applications/{applicationId}/conversation` | Only from an application: 201 new (while the application is active), 200 the existing thread reused. |
| `providerApplicationApi.list` | GET | `/providers/{providerId}/applications?…` | `unseen: true` with `size: 1` is the menu count (`totalElements`). |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Applications

Route `/panel/applications`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApplicationApi.listForCourse` | GET | `/providers/{providerId}/courses/{courseId}/applications?…` | List for course (providerApplication) |
| `providerApplicationApi.list` | GET | `/providers/{providerId}/applications?…` | `unseen: true` with `size: 1` is the menu count (`totalElements`). |
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `providerChatApi.startFromApplication` | POST | `/providers/{providerId}/applications/{applicationId}/conversation` | Only from an application: 201 new (while the application is active), 200 the existing thread reused. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Course Shell

Route `/panel/courses/new, /panel/courses/:id (frame)`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApi.get` | GET | `/providers/{providerId}` | Get (provider) |
| `providerApi.locations` | GET | `/providers/{providerId}/locations` | Locations (provider) |
| `courseJoinApi.count` | GET | `/providers/{providerId}/course-joins/count?…` | All pending joins of the kurum, or of one course with `courseId` (overdue ones are not counted). |
| `providerApplicationApi.listForCourse` | GET | `/providers/{providerId}/courses/{courseId}/applications?…` | List for course (providerApplication) |
| `courseApi.get` | GET | `/providers/{providerId}/courses/{courseId}` | Get (course) |
| `courseApi.create` | POST | `/providers/{providerId}/courses` | 201, always a DRAFT. |
| `courseApi.update` | PUT | `/providers/{providerId}/courses/{courseId}` | A full replace; `version` is required (409 STALE_VERSION on an old one). |
| `courseApi.publish` | POST | `/providers/{providerId}/courses/{courseId}/publish` | DRAFT to PUBLISHED. 409 PROVIDER_INCOMPLETE, COURSE_ON_ADMIN_HOLD, INVALID_COURSE_STATE; 403 MEMBERSHIP_REQUIRED / PLAN_LIMIT_REACHED. |
| `courseApi.setAccepting` | PUT | `/providers/{providerId}/courses/{courseId}/accepting-applications` | Set accepting (course) |
| `courseApi.unpublish` | POST | `/providers/{providerId}/courses/{courseId}/unpublish` | Unpublish (course) |
| `courseApi.duplicate` | POST | `/providers/{providerId}/courses/{courseId}/duplicate` | 201, a new draft named "<name> (kopya)". |
| `courseApi.archive` | POST | `/providers/{providerId}/courses/{courseId}/archive` | Archive (course) |
| `courseApi.remove` | DELETE | `/providers/{providerId}/courses/{courseId}` | 409 COURSE_HAS_APPLICATIONS when any application exists: archive instead. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Courses

Route `/panel/courses`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `courseApi.counts` | GET | `/providers/{providerId}/courses/counts?…` | The numbers of the status tabs in one request (every status present, 0 when none); `type` narrows all numbers. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Dues

Route `/panel/dues`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `duesApi.totals` | GET | `/providers/{providerId}/dues/totals?…` | Totals (dues) |
| `duesApi.status` | GET | `/providers/{providerId}/dues/status?…` | The paid-until view: one row per student and course with aidat, sorted by course then name (a read, never gated). |
| `duesApi.exportAll` | GET | `/providers/{providerId}/dues/export?… (file .xlsx)` | The same for every course of the kurum. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Locations

Route `/panel/provider/locations`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApi.locations` | GET | `/providers/{providerId}/locations` | Locations (provider) |
| `providerApi.deleteLocation` | DELETE | `/providers/{providerId}/locations/{locationId}` | 409 LOCATION_IN_USE while a course that is not archived uses it. |
| `providerApi.geocode` | POST | `/providers/{providerId}/locations/geocode` | Suggestions only, nothing is saved. |
| `providerApi.updateLocation` | PUT | `/providers/{providerId}/locations/{locationId}` | Update location (provider) |
| `providerApi.createLocation` | POST | `/providers/{providerId}/locations` | Create location (provider) |
| `referenceApi.cities` | GET | `/reference/cities` | The 81 cities in Turkish alphabetical order (the API sends them in plate-code order). |
| `referenceApi.districts` | GET | `/reference/cities/{cityId}/districts` | Districts (reference) |
| `referenceApi.neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | Neighborhoods (reference) |
| `providerApi.addTransitStop` | POST | `/providers/{providerId}/locations/{locationId}/transit-stops` | 409 COORDINATES_REQUIRED for a venue without a pin. |
| `providerApi.deleteTransitStop` | DELETE | `/providers/{providerId}/locations/{locationId}/transit-stops/{stopId}` | Delete transit stop (provider) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Membership

Route `/panel/provider/membership`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Overview

Route `/panel`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApplicationApi.list` | GET | `/providers/{providerId}/applications?…` | `unseen: true` with `size: 1` is the menu count (`totalElements`). |
| `providerChatApi.list` | GET | `/providers/{providerId}/conversations?…` | List (providerChat) |
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `providerApi.locations` | GET | `/providers/{providerId}/locations` | Locations (provider) |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Provider Info

Route `/panel/provider`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApi.get` | GET | `/providers/{providerId}` | Get (provider) |
| `providerApi.update` | PUT | `/providers/{providerId}` | A full replace: what is left out is cleared (except `monthlySummaryEmail`). |
| `providerApi.uploadLogo` | PUT | `/providers/{providerId}/logo` | Upload logo (provider) |
| `providerApi.deleteLogo` | DELETE | `/providers/{providerId}/logo` | Delete logo (provider) |
| `providerApi.serviceAreas` | GET | `/providers/{providerId}/service-areas` | Service areas (provider) |
| `providerApi.setServiceAreas` | PUT | `/providers/{providerId}/service-areas` | Replaces the whole list (at most 50, an empty list clears it). |
| `referenceApi.cities` | GET | `/reference/cities` | The 81 cities in Turkish alphabetical order (the API sends them in plate-code order). |
| `referenceApi.districts` | GET | `/reference/cities/{cityId}/districts` | Districts (reference) |
| `referenceApi.neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | Neighborhoods (reference) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Provider New

Route `/panel/new`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApi.create` | POST | `/providers` | 201. The caller becomes OWNER. |
| `providerApi.acceptInvitation` | POST | `/provider-invitations/accept` | Accept an invitation: the code from the email. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Settings

Route `/panel/provider/settings`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `accountApi.get` | GET | `/accounts/{accountId}` | Get (account) |
| `providerApi.locations` | GET | `/providers/{providerId}/locations` | Locations (provider) |
| `providerApi.invitations` | GET | `/providers/{providerId}/invitations` | Invitations (provider) |
| `providerApi.members` | GET | `/providers/{providerId}/members` | Members (provider) |
| `providerApi.sendDeletionCode` | POST | `/providers/{providerId}/deletion-code` | Owner, accounts without a password only (409 PASSWORD_REAUTH_REQUIRED otherwise). |
| `providerApi.remove` | DELETE | `/providers/{providerId}` | Owner, with re-authentication. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Stats

Route `/panel/stats`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `statsApi.funnel` | GET | `/providers/{providerId}/stats/funnel?…` | Needs the STATS_FUNNEL feature: 403 PLAN_FEATURE_NOT_INCLUDED once plans are enforced. |
| `statsApi.applications` | GET | `/providers/{providerId}/stats/applications?…` | Applications (stats) |
| `statsApi.whoApplies` | GET | `/providers/{providerId}/stats/who-applies?…` | Who applies (stats) |
| `statsApi.demand` | GET | `/providers/{providerId}/stats/demand?…` | Needs STATS_DEMAND_INSIGHTS; has no course filter. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Student New

Route `/panel/students/new`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `studentApi.create` | POST | `/providers/{providerId}/students` | 201, a MANUAL student. |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Student

Route `/panel/students/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `studentApi.get` | GET | `/providers/{providerId}/students/{studentId}` | Get (student) |
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `studentApi.update` | PUT | `/providers/{providerId}/students/{studentId}` | A full replace of the editable form; `version` is required (409 STALE_VERSION). |
| `studentApi.setStatus` | POST | `/providers/{providerId}/students/{studentId}/status` | 409 STUDENT_HAS_APPLICATION_ENROLMENTS while an application enrolment is open. |
| `studentApi.remove` | DELETE | `/providers/{providerId}/students/{studentId}` | 204, MANUAL students only (409 STUDENT_FROM_APPLICATION / STUDENT_NOT_MANUAL / STUDENT_HAS_EQUIPMENT_OUT). |
| `studentApi.attendance` | GET | `/providers/{providerId}/students/{studentId}/attendance?…` | The marks of one student across the courses of the kurum, newest first, with the summary over every match (never gated by the plan). |
| `duesApi.history` | GET | `/providers/{providerId}/students/{studentId}/dues?…` | The records of one student across the courses of the kurum, cancelled ones too, newest period first. |
| `equipmentApi.studentEquipment` | GET | `/providers/{providerId}/students/{studentId}/equipment?…` | What a student holds now and held before. |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `studentApi.updateEnrolment` | PUT | `/providers/{providerId}/students/{studentId}/enrolments/{enrolmentId}` | Update enrolment (student) |
| `studentApi.endEnrolment` | POST | `/providers/{providerId}/students/{studentId}/enrolments/{enrolmentId}/end` | 409 ENROLMENT_FROM_APPLICATION for an enrolment an application opened. |
| `studentApi.enrol` | POST | `/providers/{providerId}/students/{studentId}/enrolments` | 201. 409 NO_ACTIVE_DISCOUNT when `keepDiscountedPrice` is set and the course has no active İndirim. |

### Students

Route `/panel/students`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `studentApi.list` | GET | `/providers/{providerId}/students?…` | List (student) |
| `studentApi.counts` | GET | `/providers/{providerId}/students/counts?…` | The numbers of the status tabs (ACTIVE, PASSIVE), computed with the same filters as the list. |
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `courseJoinApi.count` | GET | `/providers/{providerId}/course-joins/count?…` | All pending joins of the kurum, or of one course with `courseId` (overdue ones are not counted). |
| `attendanceApi.exportAll` | GET | `/providers/{providerId}/attendance/export?from&to&acknowledgeKvkk (file .xlsx)` | The same Excel file for every course of the kurum. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Team

Route `/panel/provider/team`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApi.members` | GET | `/providers/{providerId}/members` | Members (provider) |
| `providerApi.invitations` | GET | `/providers/{providerId}/invitations` | Invitations (provider) |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |
| `providerApi.invite` | POST | `/providers/{providerId}/invitations` | 201. The code goes to the invitee by email; the answer never has it. |
| `providerApi.revokeInvitation` | DELETE | `/providers/{providerId}/invitations/{invitationId}` | Revoke invitation (provider) |
| `providerApi.changeRole` | PUT | `/providers/{providerId}/members/{accountId}` | Change role (provider) |
| `providerApi.removeMember` | DELETE | `/providers/{providerId}/members/{accountId}` | Remove member (provider) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Course Applications tab

Route `.../applications`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `providerApplicationApi.listForCourse` | GET | `/providers/{providerId}/courses/{courseId}/applications?…` | List for course (providerApplication) |
| `providerApplicationApi.list` | GET | `/providers/{providerId}/applications?…` | `unseen: true` with `size: 1` is the menu count (`totalElements`). |
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `providerChatApi.startFromApplication` | POST | `/providers/{providerId}/applications/{applicationId}/conversation` | Only from an application: 201 new (while the application is active), 200 the existing thread reused. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Course Attendance Form tab

Route `.../attendance/new, .../attendance/:sessionId`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `attendanceApi.get` | GET | `/providers/{providerId}/courses/{courseId}/attendance/{sessionId}` | Get (attendance) |
| `attendanceApi.roster` | GET | `/providers/{providerId}/courses/{courseId}/attendance/roster?…` | The students with an enrolment open on the Turkish day of `at` (an ISO instant; without it: now). |
| `attendanceApi.create` | POST | `/providers/{providerId}/courses/{courseId}/attendance` | 201. Roster students that are not listed are saved absent. |
| `attendanceApi.update` | PUT | `/providers/{providerId}/courses/{courseId}/attendance/{sessionId}` | A full replace of the time and the entries; `version` is required (409 STALE_VERSION). |
| `attendanceApi.remove` | DELETE | `/providers/{providerId}/courses/{courseId}/attendance/{sessionId}` | 204; the entries go with it. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Course Attendance tab

Route `.../attendance`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `attendanceApi.list` | GET | `/providers/{providerId}/courses/{courseId}/attendance?…` | List (attendance) |
| `attendanceApi.summary` | GET | `/providers/{providerId}/courses/{courseId}/attendance/summary?…` | Counts of the course (marks of all students), or of one student with `studentId`; a day range is optional. |
| `studentApi.list` | GET | `/providers/{providerId}/students?…` | List (student) |
| `attendanceApi.exportFile` | GET | `/providers/{providerId}/courses/{courseId}/attendance/export?from&to&acknowledgeKvkk (file .xlsx)` | Downloads the .xlsx and returns the file name. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Course Dues Record tab

Route `.../dues/:duesId`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `duesApi.get` | GET | `/providers/{providerId}/courses/{courseId}/dues/{duesId}` | One record, also a cancelled one. |
| `duesApi.correct` | PUT | `/providers/{providerId}/courses/{courseId}/dues/{duesId}` | The amount, the paid-on day and the note change (a missing note clears it); `version` is required (409 STALE_VERSION, 409 DUES_CANCELLED). |
| `duesApi.cancel` | POST | `/providers/{providerId}/courses/{courseId}/dues/{duesId}/cancel` | The reason is required. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Course Dues tab

Route `.../dues`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `duesApi.course` | GET | `/providers/{providerId}/courses/{courseId}/dues?…` | The records of the period that holds `period` (a day; default today; ignored for ONE_TIME) and the students with no record. |
| `duesApi.record` | POST | `/providers/{providerId}/courses/{courseId}/dues` | 201. 409 DUES_ALREADY_RECORDED; 400 STUDENT_NOT_ENROLLED, DUES_PERIOD_REQUIRED, DUES_PERIOD_INVALID, DUES_PAID_ON_INVALID. |
| `duesApi.multiPeriod` | POST | `/providers/{providerId}/courses/{courseId}/dues/multi-period` | 201, one record per period, oldest first; all or nothing (at most 36 periods). |
| `duesApi.bulk` | POST | `/providers/{providerId}/courses/{courseId}/dues/bulk` | One period for many students (at most 200); a student that already has a record is skipped and listed. |
| `duesApi.exportCourse` | GET | `/providers/{providerId}/courses/{courseId}/dues/export?… (file .xlsx)` | Downloads the .xlsx of one course and returns the file name. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Course Info tab

Route `/panel/courses/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `referenceApi.branchCategories` | GET | `/reference/branch-categories?type={type}` | The categories of one course type , in the API's order. |
| `referenceApi.branches` | GET | `/reference/branches?type={type}` | The branches of one course type with their sub-branches , in Turkish name order. |

### Course Members tab

Route `.../members`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `studentApi.list` | GET | `/providers/{providerId}/students?…` | List (student) |
| `courseJoinApi.getCode` | GET | `/providers/{providerId}/courses/{courseId}/join-code` | 404 JOIN_CODE_NOT_FOUND when the course has no code yet (or is archived). |
| `courseJoinApi.saveCode` | PUT | `/providers/{providerId}/courses/{courseId}/join-code` | Creates the code on the first call, later changes the end date and the switch. |
| `courseJoinApi.renewCode` | POST | `/providers/{providerId}/courses/{courseId}/join-code/renew` | A new code in the same row; the old one stops working at once. |
| `courseJoinApi.list` | GET | `/providers/{providerId}/course-joins?…` | List (courseJoin) |
| `courseJoinApi.accept` | POST | `/providers/{providerId}/course-joins/{joinId}/accept` | With `studentId` the join is matched to that student; without, a new student is created (or the account's own is reused). |
| `courseJoinApi.reject` | POST | `/providers/{providerId}/course-joins/{joinId}/reject` | Reject (courseJoin) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Course Schedule tab

Route `/panel/courses/:id/schedule`

_No call of its own: it edits the course held by the course frame and saves through `courseApi.update` / `courseApi.create` (see Course Shell and Course Info tab)._

### Course Space tab

Route `.../space`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `spaceStaffApi.events` | GET | `/providers/{providerId}/courses/{courseId}/events?…` | Upcoming (soonest first) or, with past, the events that are over (newest first). |
| `spaceStaffApi.announcements` | GET | `/providers/{providerId}/courses/{courseId}/announcements?…` | Announcements (spaceStaff) |
| `spaceStaffApi.updateAnnouncement` | PUT | `/providers/{providerId}/courses/{courseId}/announcements/{id}` | Update announcement (spaceStaff) |
| `spaceStaffApi.createAnnouncement` | POST | `/providers/{providerId}/courses/{courseId}/announcements` | Create announcement (spaceStaff) |
| `spaceStaffApi.updateEvent` | PUT | `/providers/{providerId}/courses/{courseId}/events/{id}` | Update event (spaceStaff) |
| `spaceStaffApi.createEvent` | POST | `/providers/{providerId}/courses/{courseId}/events` | Needs COURSE_SPACE_EVENTS (403 PLAN_FEATURE_NOT_INCLUDED while the plan check is on). |
| `spaceStaffApi.deleteAnnouncement` | DELETE | `/providers/{providerId}/courses/{courseId}/announcements/{id}` | Delete announcement (spaceStaff) |
| `spaceStaffApi.deleteEvent` | DELETE | `/providers/{providerId}/courses/{courseId}/events/{id}` | Delete event (spaceStaff) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Equipment Adjust

Route `/panel/equipment/:itemId/adjust`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `equipmentApi.adjust` | POST | `/providers/{providerId}/equipment/{itemId}/adjustments` | Sayımı düzelt. 409 EQUIPMENT_BELOW_OUT. |
| `equipmentApi.get` | GET | `/providers/{providerId}/equipment/{itemId}` | Get (equipment) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Equipment Give

Route `/panel/equipment/:itemId/give`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `courseApi.list` | GET | `/providers/{providerId}/courses?…` | `status` filters; without it every course is listed, archived ones too. |
| `studentApi.get` | GET | `/providers/{providerId}/students/{studentId}` | Get (student) |
| `equipmentApi.giveCourse` | POST | `/providers/{providerId}/equipment/{itemId}/loans/course` | 201. The same quantity to every student with an open enrolment in the course (at most 200). |
| `equipmentApi.give` | POST | `/providers/{providerId}/equipment/{itemId}/loans` | 201. Ver to 1 to 200 students, all or nothing. |
| `studentApi.list` | GET | `/providers/{providerId}/students?…` | List (student) |
| `equipmentApi.get` | GET | `/providers/{providerId}/equipment/{itemId}` | Get (equipment) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Equipment Import

Route `/panel/equipment/import`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `equipmentApi.downloadTemplate` | GET | `/providers/{providerId}/equipment/import/template?format&lang (file)` | The upload template in the language of the screen; open on every plan. |
| `equipmentApi.importCheck` | POST | `/providers/{providerId}/equipment/import/check?…` | Reads the file and answers row by row; saves nothing. |
| `equipmentApi.importConfirm` | POST | `/providers/{providerId}/equipment/import/confirm?…` | Saves every non-error row in one transaction. |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Equipment Increase

Route `/panel/equipment/:itemId/increase`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `equipmentApi.increase` | POST | `/providers/{providerId}/equipment/{itemId}/increase` | Adet artır. The reason is PURCHASED, set by the API. |
| `equipmentApi.get` | GET | `/providers/{providerId}/equipment/{itemId}` | Get (equipment) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Equipment Item

Route `/panel/equipment/:itemId`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `equipmentApi.update` | PUT | `/providers/{providerId}/equipment/{itemId}` | Name and note only (the total never changes here); `version` is required (409 STALE_VERSION). |
| `equipmentApi.loans` | GET | `/providers/{providerId}/equipment/{itemId}/loans?…` | The loans of one item; `status` ALL (default), OPEN or CLOSED. |
| `equipmentApi.history` | GET | `/providers/{providerId}/equipment/{itemId}/history?…` | Loans and adjustments of one item, newest first. |
| `equipmentApi.remove` | DELETE | `/providers/{providerId}/equipment/{itemId}` | 204, only when no loan row ever existed (409 EQUIPMENT_HAS_LOANS). |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `equipmentApi.get` | GET | `/providers/{providerId}/equipment/{itemId}` | Get (equipment) |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Equipment New

Route `/panel/equipment/new`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `equipmentApi.create` | POST | `/providers/{providerId}/equipment` | 201. 409 EQUIPMENT_ALREADY_EXISTS with `details.existing {id, name, totalQuantity}`. |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Equipment Overdue

Route `/panel/equipment/overdue`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `equipmentApi.overdue` | GET | `/providers/{providerId}/equipment/overdue?…` | Open returnable loans whose expected-back day is before today. |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |

### Equipment Return

Route `/panel/equipment/:itemId/loans/:loanId/return`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `equipmentApi.loans` | GET | `/providers/{providerId}/equipment/{itemId}/loans?…` | The loans of one item; `status` ALL (default), OPEN or CLOSED. |
| `equipmentApi.returnLoan` | POST | `/providers/{providerId}/equipment/{itemId}/loans/{loanId}/return` | Geri al; a partial return is allowed. |
| `equipmentApi.get` | GET | `/providers/{providerId}/equipment/{itemId}` | Get (equipment) |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |

### Equipment

Route `/panel/equipment`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `equipmentApi.list` | GET | `/providers/{providerId}/equipment?…` | List (equipment) |
| `equipmentApi.overdue` | GET | `/providers/{providerId}/equipment/overdue?…` | Open returnable loans whose expected-back day is before today. |
| `equipmentApi.exportAll` | GET | `/providers/{providerId}/equipment/export?acknowledgeKvkk=true (file .xlsx)` | Downloads the .xlsx of the stock and of who holds what; returns the file name. |
| `providerApi.forAccount` | GET | `/accounts/{accountId}/provider` | The provider this account manages (the full answer, `myRole` included). |
| `providerApi.membership` | GET | `/providers/{providerId}/membership` | Membership (provider) |


## 7. Admin (web only, not planned for iOS)

### Admin Account

Route `/admin/accounts/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.account` | GET | `/admin/accounts/{accountId}` | Logged. Has the email, phone and birth date: the one place they are shown. |
| `adminApi.deleteAccount` | DELETE | `/admin/accounts/{accountId}` | 409 SOLE_PROVIDER_OWNER, ADMIN_ACCOUNT_PROTECTED. |
| `adminApi.suspendAccount` | POST | `/admin/accounts/{accountId}/suspend` | Suspend account (admin) |
| `adminApi.reactivateAccount` | POST | `/admin/accounts/{accountId}/reactivate` | Reactivate account (admin) |
| `adminApi.editAccount` | PATCH | `/admin/accounts/{accountId}` | Edit account (admin) |
| `referenceApi.cities` | GET | `/reference/cities` | The 81 cities in Turkish alphabetical order (the API sends them in plate-code order). |
| `referenceApi.districts` | GET | `/reference/cities/{cityId}/districts` | Districts (reference) |
| `referenceApi.neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | Neighborhoods (reference) |

### Admin Accounts

Route `/admin/accounts`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.accounts` | GET | `/admin/accounts?…` | No email, phone or birth date in the items. |
| `adminApi.lookupAccount` | POST | `/admin/accounts/lookup` | The exact email goes in the body, never in the address. |
| `referenceApi.neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | Neighborhoods (reference) |
| `referenceApi.districts` | GET | `/reference/cities/{cityId}/districts` | Districts (reference) |
| `referenceApi.cities` | GET | `/reference/cities` | The 81 cities in Turkish alphabetical order (the API sends them in plate-code order). |

### Admin Activity

Route `/admin/activity`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.activity` | GET | `/admin/activity?…` | Activity (admin) |

### Admin Application

Route `/admin/applications/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.application` | GET | `/admin/applications/{applicationId}` | Logged. |

### Admin Applications

Route `/admin/applications`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.applications` | GET | `/admin/applications?…` | Applications (admin) |

### Admin Branches

Route `/admin/branches`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.branches` | GET | `/admin/branches` | Branches (admin) |
| `adminApi.customBranches` | GET | `/admin/custom-branches?…` | Custom branches (admin) |
| `adminApi.promoteCustomBranch` | POST | `/admin/custom-branches/promote` | 400 VALIDATION_FAILED / *_TYPE_MISMATCH / INVALID_SLUG, 404 *_NOT_FOUND, 409 BRANCH_SLUG_EXISTS, 409 BRANCH_EXISTS (details existingId, existingKind). |

### Admin Course

Route `/admin/courses/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.course` | GET | `/admin/courses/{courseId}` | Course (admin) |
| `providerApi.get` | GET | `/providers/{providerId}` | Get (provider) |
| `providerApi.locations` | GET | `/providers/{providerId}/locations` | Locations (provider) |
| `adminApi.editCourse` | PATCH | `/admin/courses/{courseId}` | Discount fields are edited here like any other (`discountType`, `discountValue`, `discountEndsAt`; all null clears). |
| `adminApi.deleteCourse` | DELETE | `/admin/courses/{courseId}` | 409 COURSE_HAS_APPLICATIONS. |
| `adminApi.unpublishCourse` | POST | `/admin/courses/{courseId}/unpublish` | PUBLISHED to DRAFT plus admin hold; the note is shown to the provider's team. |
| `adminApi.releaseCourseHold` | POST | `/admin/courses/{courseId}/release-hold` | Release course hold (admin) |
| `referenceApi.branchCategories` | GET | `/reference/branch-categories?type={type}` | The categories of one course type , in the API's order. |
| `referenceApi.branches` | GET | `/reference/branches?type={type}` | The branches of one course type with their sub-branches , in Turkish name order. |
| `referenceApi.neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | Neighborhoods (reference) |
| `referenceApi.districts` | GET | `/reference/cities/{cityId}/districts` | Districts (reference) |
| `referenceApi.cities` | GET | `/reference/cities` | The 81 cities in Turkish alphabetical order (the API sends them in plate-code order). |

### Admin Courses

Route `/admin/courses`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.courses` | GET | `/admin/courses?…` | Courses (admin) |
| `referenceApi.neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | Neighborhoods (reference) |
| `referenceApi.districts` | GET | `/reference/cities/{cityId}/districts` | Districts (reference) |
| `referenceApi.cities` | GET | `/reference/cities` | The 81 cities in Turkish alphabetical order (the API sends them in plate-code order). |

### Admin Images

Route `/admin/images`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.images` | GET | `/admin/images?…` | Images (admin) |
| `adminApi.deleteImage` | DELETE | `/admin/images/{imageId}` | Delete image (admin) |

### Admin Memberships

Route `/admin/memberships`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.memberships` | GET | `/admin/memberships?…` | Memberships (admin) |

### Admin Overview

Route `/admin`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.overview` | GET | `/admin/overview` | Overview (admin) |

### Admin Promotion

Route `/admin/promotions/new`, `/admin/promotions/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.promotion` | GET | `/admin/promotions/{promotionId}` | Promotion (admin) |
| `adminApi.createPromotion` | POST | `/admin/promotions` | Create promotion (admin) |
| `adminApi.replacePromotion` | PUT | `/admin/promotions/{promotionId}` | Full replace; `version` is required (409 STALE_VERSION, PROMOTION_ENDED). |
| `adminApi.endPromotion` | POST | `/admin/promotions/{promotionId}/end` | ACTIVE to ENDED (409 PROMOTION_NOT_ACTIVE). |
| `adminApi.deletePromotion` | DELETE | `/admin/promotions/{promotionId}` | Drafts only (409 PROMOTION_NOT_DRAFT). |

### Admin Promotions

Route `/admin/promotions`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.promotions` | GET | `/admin/promotions?…` | Promotions (admin) |

### Admin Provider

Route `/admin/providers/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.provider` | GET | `/admin/providers/{providerId}` | Logged. |
| `providerApi.get` | GET | `/providers/{providerId}` | Get (provider) |
| `providerApi.locations` | GET | `/providers/{providerId}/locations` | Locations (provider) |
| `providerApi.serviceAreas` | GET | `/providers/{providerId}/service-areas` | Service areas (provider) |
| `adminApi.courses` | GET | `/admin/courses?…` | Courses (admin) |
| `adminApi.images` | GET | `/admin/images?…` | Images (admin) |
| `adminApi.deleteProvider` | DELETE | `/admin/providers/{providerId}` | Delete provider (admin) |
| `adminApi.deactivateProvider` | POST | `/admin/providers/{providerId}/deactivate` | Deactivate provider (admin) |
| `adminApi.activateProvider` | POST | `/admin/providers/{providerId}/activate` | Activate provider (admin) |
| `adminApi.changePlan` | POST | `/admin/providers/{providerId}/membership/plan` | Only to fix a problem; the note is required. |
| `adminApi.replaceTransitStops` | PUT | `/admin/providers/{providerId}/locations/{locationId}/transit-stops` | Replaces the whole list of stops of a location (the admin has no suggestions route). |
| `adminApi.editLocation` | PATCH | `/admin/providers/{providerId}/locations/{locationId}` | Edit location (admin) |
| `referenceApi.cities` | GET | `/reference/cities` | The 81 cities in Turkish alphabetical order (the API sends them in plate-code order). |
| `referenceApi.districts` | GET | `/reference/cities/{cityId}/districts` | Districts (reference) |
| `referenceApi.neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | Neighborhoods (reference) |
| `adminApi.editProvider` | PATCH | `/admin/providers/{providerId}` | The owner's own ProviderResponse comes back (the full profile). |

### Admin Providers

Route `/admin/providers`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.providers` | GET | `/admin/providers?…` | Providers (admin) |
| `referenceApi.neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | Neighborhoods (reference) |
| `referenceApi.districts` | GET | `/reference/cities/{cityId}/districts` | Districts (reference) |
| `referenceApi.cities` | GET | `/reference/cities` | The 81 cities in Turkish alphabetical order (the API sends them in plate-code order). |

### Admin Report

Route `/admin/reports/:id`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.report` | GET | `/admin/reports/{reportId}` | Logged by the API (ADMIN_REPORT_VIEWED). |
| `adminApi.removeMessage` | POST | `/admin/messages/{messageId}/remove` | The body becomes the fixed marker "[removed by admin]". |
| `adminApi.suspendAccount` | POST | `/admin/accounts/{accountId}/suspend` | Suspend account (admin) |
| `adminApi.unpublishCourse` | POST | `/admin/courses/{courseId}/unpublish` | PUBLISHED to DRAFT plus admin hold; the note is shown to the provider's team. |
| `adminApi.deactivateProvider` | POST | `/admin/providers/{providerId}/deactivate` | Deactivate provider (admin) |
| `adminApi.deleteImage` | DELETE | `/admin/images/{imageId}` | Delete image (admin) |
| `adminApi.resolveReport` | POST | `/admin/reports/{reportId}/resolve` | Only an OPEN report (else 409 REPORT_NOT_OPEN). |
| `adminApi.dismissReport` | POST | `/admin/reports/{reportId}/dismiss` | Dismiss report (admin) |

### Admin Reports

Route `/admin/reports`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `adminApi.reports` | GET | `/admin/reports?…` | Reports (admin) |

### Admin Two Factor

Route `/admin/two-factor`

| Call | Method | Endpoint (`/api/v1` +) | What it does |
|---|---|---|---|
| `twoFactorApi.status` | GET | `/accounts/{accountId}/two-factor` | Status (twoFactor) |
| `twoFactorApi.startEnrolment` | POST | `/accounts/{accountId}/two-factor/enrolment` | 201. Starting again before the confirm replaces the secret. |
| `twoFactorApi.confirm` | POST | `/accounts/{accountId}/two-factor/confirm` | The first 6-digit code. |


## 8. Endpoint index by API area (client surface for `KursbulKit`)

Which screens use each call is in the sections above. Counts are the number of web screens that reach the call.

### twoFactorApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `status` | GET | `/accounts/{accountId}/two-factor` | 1 |
| `startEnrolment` | POST | `/accounts/{accountId}/two-factor/enrolment` | 1 |
| `confirm` | POST | `/accounts/{accountId}/two-factor/confirm` | 1 |
| `verify` | POST | `/auth/2fa/verify` | 0 |

### applicationApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `submit` | POST | `/accounts/{accountId}/applications` | 1 |
| `list` | GET | `/accounts/{accountId}/applications?…` | 1 |
| `get` | GET | `/accounts/{accountId}/applications/{applicationId}` | 2 |
| `withdraw` | POST | `/accounts/{accountId}/applications/{applicationId}/withdraw` | 1 |
| `leave` | POST | `/accounts/{accountId}/applications/{applicationId}/leave` | 2 |
| `withdrawHealthConsent` | DELETE | `/accounts/{accountId}/applications/{applicationId}/health-consent` | 1 |

### providerApplicationApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `list` | GET | `/providers/{providerId}/applications?…` | 4 |
| `listForCourse` | GET | `/providers/{providerId}/courses/{courseId}/applications?…` | 3 |
| `get` | GET | `/providers/{providerId}/applications/{applicationId}` | 1 |
| `review` | POST | `/providers/{providerId}/applications/{applicationId}/review` | 1 |
| `tryoutInvitation` | POST | `/providers/{providerId}/applications/{applicationId}/tryout-invitation` | 1 |
| `accept` | POST | `/providers/{providerId}/applications/{applicationId}/accept` | 1 |
| `reject` | POST | `/providers/{providerId}/applications/{applicationId}/reject` | 1 |
| `remove` | POST | `/providers/{providerId}/applications/{applicationId}/remove` | 1 |

### attendanceApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `summary` | GET | `/providers/{providerId}/courses/{courseId}/attendance/summary?…` | 1 |
| `exportAll` | GET | `/providers/{providerId}/attendance/export?from&to&acknowledgeKvkk (file .xlsx)` | 1 |
| `roster` | GET | `/providers/{providerId}/courses/{courseId}/attendance/roster?…` | 1 |
| `list` | GET | `/providers/{providerId}/courses/{courseId}/attendance?…` | 1 |
| `get` | GET | `/providers/{providerId}/courses/{courseId}/attendance/{sessionId}` | 1 |
| `create` | POST | `/providers/{providerId}/courses/{courseId}/attendance` | 1 |
| `update` | PUT | `/providers/{providerId}/courses/{courseId}/attendance/{sessionId}` | 1 |
| `remove` | DELETE | `/providers/{providerId}/courses/{courseId}/attendance/{sessionId}` | 1 |
| `exportFile` | GET | `/providers/{providerId}/courses/{courseId}/attendance/export?from&to&acknowledgeKvkk (file .xlsx)` | 1 |

### authApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `register` | POST | `/auth/register` | 1 |
| `login` | POST | `/auth/login` | 0 |
| `refresh` | POST | `/auth/refresh` | 0 |
| `logout` | POST | `/auth/logout` | 0 |
| `requestPasswordReset` | POST | `/auth/password-reset/request` | 1 |
| `confirmPasswordReset` | POST | `/auth/password-reset/confirm` | 1 |
| `google` | POST | `/auth/google` | 1 |
| `apple` | POST | `/auth/apple` | 1 |
| `socialComplete` | POST | `/auth/social/complete` | 1 |

### accountApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `get` | GET | `/accounts/{accountId}` | 6 |
| `confirmEmail` | POST | `/accounts/{accountId}/email-verification/confirm` | 1 |
| `resendEmailCode` | POST | `/accounts/{accountId}/email-verification/resend` | 1 |
| `updateProfile` | PUT | `/accounts/{accountId}/profile` | 1 |
| `branchInterests` | GET | `/accounts/{accountId}/branch-interests` | 1 |
| `setBranchInterests` | PUT | `/accounts/{accountId}/branch-interests` | 1 |
| `savedCourseIds` | GET | `/accounts/{accountId}/saved-courses/ids` | 6 |
| `savedCourses` | GET | `/accounts/{accountId}/saved-courses?page=…&size={size}` | 1 |
| `saveCourse` | PUT | `/accounts/{accountId}/saved-courses/{courseId}` | 6 |
| `unsaveCourse` | DELETE | `/accounts/{accountId}/saved-courses/{courseId}` | 6 |
| `changePassword` | PUT | `/accounts/{accountId}/password` | 1 |
| `sendEmailChangeCode` | POST | `/accounts/{accountId}/email-change/code` | 1 |
| `requestEmailChange` | POST | `/accounts/{accountId}/email-change` | 1 |
| `confirmEmailChange` | POST | `/accounts/{accountId}/email-change/confirm` | 1 |
| `sessions` | GET | `/accounts/{accountId}/sessions` | 1 |
| `endSession` | DELETE | `/accounts/{accountId}/sessions/{sessionId}` | 1 |
| `revokeAllSessions` | POST | `/accounts/{accountId}/sessions/revoke-all` | 1 |
| `identities` | GET | `/accounts/{accountId}/identities` | 1 |
| `linkGoogle` | POST | `/accounts/{accountId}/identities/google` | 1 |
| `linkApple` | POST | `/accounts/{accountId}/identities/apple` | 1 |
| `unlinkIdentity` | DELETE | `/accounts/{accountId}/identities/{identityId}` | 1 |
| `sendDeletionCode` | POST | `/accounts/{accountId}/deletion-code` | 1 |
| `deleteAccount` | DELETE | `/accounts/{accountId}` | 1 |
| `exportData` | GET | `/accounts/{accountId}/data-export` | 1 |

### userChatApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `start` | POST | `/accounts/{accountId}/conversations` | 1 |
| `list` | GET | `/accounts/{accountId}/conversations?…` | 1 |
| `get` | GET | `/accounts/{accountId}/conversations/{id}` | 1 |
| `messages` | GET | `/accounts/{accountId}/conversations/{id}/messages?…` | 1 |
| `send` | POST | `/accounts/{accountId}/conversations/{id}/messages` | 1 |
| `markRead` | POST | `/accounts/{accountId}/conversations/{id}/read` | 1 |
| `block` | POST | `/accounts/{accountId}/conversations/{id}/block` | 1 |
| `unblock` | POST | `/accounts/{accountId}/conversations/{id}/unblock` | 2 |
| `blocks` | GET | `/accounts/{accountId}/blocks` | 1 |

### providerChatApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `startFromApplication` | POST | `/providers/{providerId}/applications/{applicationId}/conversation` | 3 |
| `list` | GET | `/providers/{providerId}/conversations?…` | 2 |
| `get` | GET | `/providers/{providerId}/conversations/{id}` | 1 |
| `messages` | GET | `/providers/{providerId}/conversations/{id}/messages?…` | 1 |
| `send` | POST | `/providers/{providerId}/conversations/{id}/messages` | 1 |
| `markRead` | POST | `/providers/{providerId}/conversations/{id}/read` | 1 |
| `block` | POST | `/providers/{providerId}/conversations/{id}/block` | 1 |
| `unblock` | POST | `/providers/{providerId}/conversations/{id}/unblock` | 1 |

### reportApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `create` | POST | `/accounts/{accountId}/reports` | 3 |
| `list` | GET | `/accounts/{accountId}/reports?…` | 0 |

### courseJoinApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `getCode` | GET | `/providers/{providerId}/courses/{courseId}/join-code` | 1 |
| `saveCode` | PUT | `/providers/{providerId}/courses/{courseId}/join-code` | 1 |
| `renewCode` | POST | `/providers/{providerId}/courses/{courseId}/join-code/renew` | 1 |
| `list` | GET | `/providers/{providerId}/course-joins?…` | 1 |
| `count` | GET | `/providers/{providerId}/course-joins/count?…` | 2 |
| `accept` | POST | `/providers/{providerId}/course-joins/{joinId}/accept` | 1 |
| `reject` | POST | `/providers/{providerId}/course-joins/{joinId}/reject` | 1 |

### courseJoinUserApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `lookup` | POST | `/accounts/{accountId}/course-joins/lookup` | 1 |
| `create` | POST | `/accounts/{accountId}/course-joins` | 1 |
| `list` | GET | `/accounts/{accountId}/course-joins?…` | 1 |
| `get` | GET | `/accounts/{accountId}/course-joins/{joinId}` | 0 |
| `withdraw` | POST | `/accounts/{accountId}/course-joins/{joinId}/withdraw` | 1 |

### spaceStaffApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `announcements` | GET | `/providers/{providerId}/courses/{courseId}/announcements?…` | 1 |
| `createAnnouncement` | POST | `/providers/{providerId}/courses/{courseId}/announcements` | 1 |
| `updateAnnouncement` | PUT | `/providers/{providerId}/courses/{courseId}/announcements/{id}` | 1 |
| `deleteAnnouncement` | DELETE | `/providers/{providerId}/courses/{courseId}/announcements/{id}` | 1 |
| `events` | GET | `/providers/{providerId}/courses/{courseId}/events?…` | 1 |
| `createEvent` | POST | `/providers/{providerId}/courses/{courseId}/events` | 1 |
| `updateEvent` | PUT | `/providers/{providerId}/courses/{courseId}/events/{id}` | 1 |
| `deleteEvent` | DELETE | `/providers/{providerId}/courses/{courseId}/events/{id}` | 1 |
| `members` | GET | `/providers/{providerId}/courses/{courseId}/members?…` | 0 |

### spaceMemberApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `myCourses` | GET | `/accounts/{accountId}/courses?…` | 3 |
| `announcements` | GET | `/accounts/{accountId}/courses/{courseId}/announcements?…` | 1 |
| `markAnnouncementRead` | POST | `/accounts/{accountId}/courses/{courseId}/announcements/{id}/read` | 1 |
| `events` | GET | `/accounts/{accountId}/courses/{courseId}/events?…` | 1 |
| `markEventRead` | POST | `/accounts/{accountId}/courses/{courseId}/events/{id}/read` | 1 |
| `upcomingEvents` | GET | `/accounts/{accountId}/events?…` | 1 |

### notificationApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `list` | GET | `/accounts/{accountId}/notifications?…` | 1 |
| `unreadCount` | GET | `/accounts/{accountId}/notifications/unread-count` | 2 |
| `markRead` | POST | `/accounts/{accountId}/notifications/{id}/read` | 1 |
| `markAllRead` | POST | `/accounts/{accountId}/notifications/read-all` | 1 |
| `preferences` | GET | `/accounts/{accountId}/notification-preferences` | 1 |
| `savePreferences` | PUT | `/accounts/{accountId}/notification-preferences` | 1 |

### courseApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `counts` | GET | `/providers/{providerId}/courses/counts?…` | 1 |
| `list` | GET | `/providers/{providerId}/courses?…` | 11 |
| `get` | GET | `/providers/{providerId}/courses/{courseId}` | 2 |
| `create` | POST | `/providers/{providerId}/courses` | 1 |
| `update` | PUT | `/providers/{providerId}/courses/{courseId}` | 1 |
| `remove` | DELETE | `/providers/{providerId}/courses/{courseId}` | 1 |
| `publish` | POST | `/providers/{providerId}/courses/{courseId}/publish` | 1 |
| `unpublish` | POST | `/providers/{providerId}/courses/{courseId}/unpublish` | 1 |
| `archive` | POST | `/providers/{providerId}/courses/{courseId}/archive` | 1 |
| `duplicate` | POST | `/providers/{providerId}/courses/{courseId}/duplicate` | 1 |
| `setAccepting` | PUT | `/providers/{providerId}/courses/{courseId}/accepting-applications` | 1 |

### duesApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `status` | GET | `/providers/{providerId}/dues/status?…` | 1 |
| `course` | GET | `/providers/{providerId}/courses/{courseId}/dues?…` | 1 |
| `record` | POST | `/providers/{providerId}/courses/{courseId}/dues` | 1 |
| `bulk` | POST | `/providers/{providerId}/courses/{courseId}/dues/bulk` | 1 |
| `multiPeriod` | POST | `/providers/{providerId}/courses/{courseId}/dues/multi-period` | 1 |
| `get` | GET | `/providers/{providerId}/courses/{courseId}/dues/{duesId}` | 1 |
| `correct` | PUT | `/providers/{providerId}/courses/{courseId}/dues/{duesId}` | 1 |
| `cancel` | POST | `/providers/{providerId}/courses/{courseId}/dues/{duesId}/cancel` | 1 |
| `history` | GET | `/providers/{providerId}/students/{studentId}/dues?…` | 1 |
| `totals` | GET | `/providers/{providerId}/dues/totals?…` | 1 |
| `exportCourse` | GET | `/providers/{providerId}/courses/{courseId}/dues/export?… (file .xlsx)` | 1 |
| `exportAll` | GET | `/providers/{providerId}/dues/export?… (file .xlsx)` | 1 |

### equipmentApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `list` | GET | `/providers/{providerId}/equipment?…` | 1 |
| `create` | POST | `/providers/{providerId}/equipment` | 1 |
| `get` | GET | `/providers/{providerId}/equipment/{itemId}` | 5 |
| `update` | PUT | `/providers/{providerId}/equipment/{itemId}` | 1 |
| `remove` | DELETE | `/providers/{providerId}/equipment/{itemId}` | 1 |
| `increase` | POST | `/providers/{providerId}/equipment/{itemId}/increase` | 1 |
| `adjust` | POST | `/providers/{providerId}/equipment/{itemId}/adjustments` | 1 |
| `history` | GET | `/providers/{providerId}/equipment/{itemId}/history?…` | 1 |
| `give` | POST | `/providers/{providerId}/equipment/{itemId}/loans` | 1 |
| `giveCourse` | POST | `/providers/{providerId}/equipment/{itemId}/loans/course` | 1 |
| `returnLoan` | POST | `/providers/{providerId}/equipment/{itemId}/loans/{loanId}/return` | 1 |
| `loans` | GET | `/providers/{providerId}/equipment/{itemId}/loans?…` | 2 |
| `overdue` | GET | `/providers/{providerId}/equipment/overdue?…` | 2 |
| `studentEquipment` | GET | `/providers/{providerId}/students/{studentId}/equipment?…` | 1 |
| `exportAll` | GET | `/providers/{providerId}/equipment/export?acknowledgeKvkk=true (file .xlsx)` | 1 |
| `downloadTemplate` | GET | `/providers/{providerId}/equipment/import/template?format&lang (file)` | 1 |
| `importCheck` | POST | `/providers/{providerId}/equipment/import/check?…` | 1 |
| `importConfirm` | POST | `/providers/{providerId}/equipment/import/confirm?…` | 1 |

### legalApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `versions` | GET | `/legal/versions` | 3 |

### providerApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `forAccount` | GET | `/accounts/{accountId}/provider` | 34 |
| `create` | POST | `/providers` | 1 |
| `get` | GET | `/providers/{providerId}` | 4 |
| `update` | PUT | `/providers/{providerId}` | 1 |
| `acceptInvitation` | POST | `/provider-invitations/accept` | 1 |
| `sendDeletionCode` | POST | `/providers/{providerId}/deletion-code` | 1 |
| `remove` | DELETE | `/providers/{providerId}` | 1 |
| `uploadLogo` | PUT | `/providers/{providerId}/logo` | 1 |
| `deleteLogo` | DELETE | `/providers/{providerId}/logo` | 1 |
| `serviceAreas` | GET | `/providers/{providerId}/service-areas` | 2 |
| `setServiceAreas` | PUT | `/providers/{providerId}/service-areas` | 1 |
| `members` | GET | `/providers/{providerId}/members` | 2 |
| `changeRole` | PUT | `/providers/{providerId}/members/{accountId}` | 1 |
| `removeMember` | DELETE | `/providers/{providerId}/members/{accountId}` | 1 |
| `invitations` | GET | `/providers/{providerId}/invitations` | 2 |
| `invite` | POST | `/providers/{providerId}/invitations` | 1 |
| `revokeInvitation` | DELETE | `/providers/{providerId}/invitations/{invitationId}` | 1 |
| `membership` | GET | `/providers/{providerId}/membership` | 21 |
| `locations` | GET | `/providers/{providerId}/locations` | 6 |
| `createLocation` | POST | `/providers/{providerId}/locations` | 1 |
| `updateLocation` | PUT | `/providers/{providerId}/locations/{locationId}` | 1 |
| `deleteLocation` | DELETE | `/providers/{providerId}/locations/{locationId}` | 1 |
| `geocode` | POST | `/providers/{providerId}/locations/geocode` | 1 |
| `addTransitStop` | POST | `/providers/{providerId}/locations/{locationId}/transit-stops` | 1 |
| `deleteTransitStop` | DELETE | `/providers/{providerId}/locations/{locationId}/transit-stops/{stopId}` | 1 |

### referenceApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `cities` | GET | `/reference/cities` | 9 |
| `districts` | GET | `/reference/cities/{cityId}/districts` | 9 |
| `neighborhoods` | GET | `/reference/districts/{districtId}/neighborhoods` | 9 |
| `branchCategories` | GET | `/reference/branch-categories?type={type}` | 2 |
| `branches` | GET | `/reference/branches?type={type}` | 4 |

### searchApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `courses` | GET | `/courses/search?…` | 1 |
| `map` | GET | `/courses/map?…` | 1 |
| `clusters` | GET | `/courses/map/clusters?…` | 1 |
| `course` | GET | `/courses/{courseId}/public` | 6 |
| `provider` | GET | `/providers/{providerId}/public` | 2 |
| `applyStart` | POST | `/courses/{courseId}/events/apply-start` | 1 |
| `contactTap` | POST | `/courses/{courseId}/events/contact-tap` | 1 |

### statsApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `funnel` | GET | `/providers/{providerId}/stats/funnel?…` | 1 |
| `applications` | GET | `/providers/{providerId}/stats/applications?…` | 1 |
| `whoApplies` | GET | `/providers/{providerId}/stats/who-applies?…` | 1 |
| `demand` | GET | `/providers/{providerId}/stats/demand?…` | 1 |

### studentApi

| Call | Method | Endpoint | Screens |
|---|---|---|---|
| `list` | GET | `/providers/{providerId}/students?…` | 4 |
| `counts` | GET | `/providers/{providerId}/students/counts?…` | 1 |
| `attendance` | GET | `/providers/{providerId}/students/{studentId}/attendance?…` | 1 |
| `get` | GET | `/providers/{providerId}/students/{studentId}` | 2 |
| `create` | POST | `/providers/{providerId}/students` | 1 |
| `update` | PUT | `/providers/{providerId}/students/{studentId}` | 1 |
| `setStatus` | POST | `/providers/{providerId}/students/{studentId}/status` | 1 |
| `remove` | DELETE | `/providers/{providerId}/students/{studentId}` | 1 |
| `enrol` | POST | `/providers/{providerId}/students/{studentId}/enrolments` | 1 |
| `endEnrolment` | POST | `/providers/{providerId}/students/{studentId}/enrolments/{enrolmentId}/end` | 1 |
| `updateEnrolment` | PUT | `/providers/{providerId}/students/{studentId}/enrolments/{enrolmentId}` | 1 |

## 9. Backend endpoints the web does not call (yet)

Found by comparing the controllers of `kursbul-api` with the web API layer. Admin controllers are left out. Useful for iOS because some of them are exactly what a phone needs.

| Method | Endpoint (`/api/v1` +) | Controller | Note for iOS |
|---|---|---|---|
| POST | `/accounts/{accountId}/consents` | AccountConsentController | Accept updated legal versions when `legalUpdateRequired` (doc 26): the iOS legal accept screen |
| POST | `/providers/{providerId}/membership/apple` | ProviderMembershipController | Attach a StoreKit purchase (JWS) to the provider (doc 27, step iOS 5) |
| POST | `/store/apple/notifications` | StoreNotificationController | Server to server; the app does not call it |
| POST | `/auth/apple/notifications` | SocialAuthController | Server to server (Apple account events) |
| GET | `/promotions` | PromotionController | "Kampanyalar" list for the user side (doc 28) |
| GET | `/providers/search` | PublicProviderController | Search providers by name |
| GET | `/reference/course-types`, `/reference/branches/{id}`, `/reference/disability-types`, `/reference/lesson-formats` | ReferenceDataController | Reference lists the web bundles or does not need |
| GET | `/accounts/{accountId}/courses/{courseId}/announcements/{id}`, `.../events/{id}` | AccountCourseSpaceController | Single announcement / event (deep link from a notification) |
| GET | `/providers/{providerId}/courses/{courseId}/announcements/{id}`, `.../events/{id}` | ProviderCourseSpaceController | Same, staff side |
| GET | `/providers/{providerId}/course-joins/{joinId}` | ProviderCourseJoinController | One join request |
| GET | `/providers/{providerId}/locations/{locationId}`, `.../transit-stops`, `.../transit-stops/suggestions` | LocationController | One location, its stops, suggested stops |
| POST / DELETE / PUT | `/providers/{providerId}/courses/{courseId}/photos`, `.../photos/{id}`, `.../photos/order` | CourseImageController | Course photos (doc 25); not in the web API layer |
| POST / DELETE / PUT | `/providers/{providerId}/locations/{locationId}/photos`, `.../photos/{id}`, `.../photos/order` | LocationImageController | Location photos (doc 25) |
| GET | `/providers/{providerId}/stats/overview` | ProviderStatsController | Overview numbers |
| GET | `/providers/{providerId}/activity` | ActivityHistoryController | Provider activity log |
| GET | `/providers/{providerId}/exports/stats.xlsx`, `.../exports/summary.pdf`, `/courses/{courseId}/exports/applicants.xlsx` | ProviderExportController | Excel / PDF exports (doc 24) |

Web calls that no screen reaches: `authApi.login/refresh/logout` and `twoFactorApi.verify` (called by the session store, section 2), `reportApi.list`, `courseJoinUserApi.get`, `spaceStaffApi.members`.

Not used by iOS yet: push devices (`/accounts/{id}/devices`, doc 35). Not in the API: Google Play purchase attach (TODO in doc 27).
