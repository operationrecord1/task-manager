# City of Trader Operations Desk

Live: https://operationrecord1.github.io/task-manager/

## Workflow

Admin now opens a temporary sandbox, not a live editing mode. Admin orders, tracking changes and notes exist only in the current tab's memory and disappear on reload, sign-out or switching person. No production order/note queries are used for this mode, and server triggers reject Admin writes from older clients. Screenshot recognition still uses the authenticated extraction service, but its results are saved only in memory. Employee records remain in Supabase. All Bangladesh times use AM/PM and the label BD.

Sign in with the provisioned account. Public signup stays disabled. Select Antor or Pranto and mark attendance; the original server check-in time stays visible all day. Each named person can check in once per Bangladesh calendar date (Asia/Dhaka, UTC+6). A remembered person with today's attendance goes straight to tasks on reload. Select Admin for access without attendance or daily check-in requirements. Admin still follows the six-day data retention rules. These selections are operating modes within the same shared authorized account, not separate login credentials or permission boundaries. Earlier unnamed attendance remains Unassigned rather than attributing it to an employee.

Tracking is the only order list. It contains order ID, product title, source order date/time and Pending/Updated status. Mark as updated after doing the work on eBay. Pending is the default view; All orders and Updated are available. Pending work does not block moving to the next section. Undo update restores a mistakenly changed status.

Refund, Order process and Customer handle collect only an order date and a short manually written update. Save & continue opens the next section. Automation and Sheet update use the same simple dated-note workflow. There is no eBay API or Google Sheets connection, and the app does not execute refunds or change eBay orders.

## Screenshot composer

Click Add screenshots, then paste with Ctrl+V or drag images onto the composer. Paste repeatedly to add more images; remove individual thumbnails before processing. Up to 10 PNG/JPEG/WebP images, 10 MB each, can be read together. The file-picker control is intentionally absent.

Browser OCR reads order-number crops independently. Detected rows are processed in small sections by the authenticated Cloudflare Worker. It extracts only order ID, product title and source date/time. Transient failures retry; completed images/sections are retained in memory for continuation. Closing/reloading the page clears this temporary progress. Cancelled runs cannot overwrite a later batch.

Review confirms the three extracted fields and the order year (screenshots often omit the year). All images are combined in chronological order. Existing IDs, repeats within the batch and dates outside the six-day window are excluded. Database uniqueness protects concurrent saves. Recognition is not guaranteed; unclear fields require correction against the preview.

Screenshots are transient inputs, not stored in Supabase. Legacy image bytes were removed through the Storage API, and legacy upload metadata and optional buyer/amount/item fields were removed. Screenshots are still transmitted to the configured Cloudflare AI service for extraction.

## Six-day retention

Today plus the previous five calendar dates are retained, using Bangladesh midnight as the rollover. For example, on December 12 the window is December 7–12 inclusive. Order retention uses the source order's displayed calendar date; chronological sorting uses its normalized timestamp with PST/PDT/UTC/GMT preserved. Attendance uses its Bangladesh work date; notes expire when either their referenced order date or submission date leaves the window.

RLS blocks expired records immediately, independently of the frontend. Validation rejects old/future orders and notes, so old screenshots cannot restore expired data. A Postgres cron job (`task-manager-six-day-cleanup`) permanently purges expired orders, notes, attendance, legacy task records and activity every minute, even with no browser open. Its own run history is capped at six days. Physical removal may lag expiry by roughly a minute under normal scheduler operation. UI updates at the Bangladesh day boundary and refreshes in the background. This governs live application data, not provider-managed backups or logs.

## Architecture and deployment

GitHub Pages serves index.html, desk.css, order-time.js and app.js. Supabase Auth, RLS, Postgres and Realtime provide the private workspace. Cloudflare Worker cityoftrader-task-manager uses an AI binding with @cf/qwen/qwen3.8-27b. The frontend publishable key is public by design; no password or service-role key belongs in repository code.

Main/root deploys to Pages. Deploy worker.js separately with the AI binding. Applied follow-ups are six-day-workflow.sql, storage-finalization.sql, legacy-attendance.sql and admin-mode.sql; these are migration records, not scripts to re-run on an initialized database. The storage finalization requires deleting legacy bytes through the Storage API first. Earlier schema.sql and status-and-dates.sql describe the prior schema.

## Verification

Rollback-only database tests cover server attendance timestamps, original timestamp preservation, per-person/day uniqueness, dated notes, old imports rejected, immediate RLS expiry, seventh-day deletion and sixth-day retention. Cron successful executions were inspected, and screenshot storage was verified empty.

Live browser checks cover attendance gate and reload persistence, unchanged original check-in, note save/next-section navigation, Ctrl+V image input, desktop/mobile layouts, and five-image extraction (30 detected rows, 12 unique real orders, all exact source timestamps, only three extracted fields, duplicates excluded). Temporary note-test data was removed; existing attendance and order statuses were preserved.

Store workspaces (desk-v10): ASAP MART and NIKO MART have separate tracking and dated task updates. Attendance is shared per person/day. Order uniqueness is (user, store, order number); duplicates and expired rows are omitted from import review. Only today and the previous five dates are retained; cleanup runs every minute and read policies hide expired records. Admin tests remain temporary and store-scoped. Validation: frontend duplicate/retention/store isolation tests passed; database duplicate constraint tested in a rolled-back transaction. Apply store-workspaces.sql after admin-sandbox.sql.


Desk v11: Refund, Customer handle and Automation use a single confirmation action. Order process uses seven Pacific calendar dates and records the exact imported order IDs confirmed at that time; new later imports are not assumed complete. Sheet update keeps six Bangladesh dates. Supabase reads use bounded retries and coalesced refreshes; transient membership failures no longer sign out the session. Last confirmed data stays visible during refresh failures, with a truthful status. Auth SDK is served locally at the existing pinned version. Apply task-flow-v11.sql. Tests cover retry recovery, concurrent refreshes, failed-read preservation, Pacific midnight, date boundaries and store-scoped order confirmation.


Desk v12: AI daily free quota exhaustion is explicitly classified. Browser OCR provides review rows when AI extraction fails; it does not guess unclear dates or IDs. Tested the two supplied screenshots: all 12 rows reached review, but 11 dates remained unclear and require manual confirmation. This fallback is not equivalent to AI extraction accuracy. Paid AI service was not enabled. Existing AI-first extraction resumes when capacity is available.


Desk v13 supersedes the AI setup above. Screenshot reading is browser-only: no image or OCR text is sent to Cloudflare, and there is no AI quota/billing path. One Tesseract worker is reused, repeat images use an in-memory SHA-256 cache (up to 10 results), and cancellation releases the worker. Unknown IDs/dates require correction before save. Right-hand timestamp rows are cross-checked to recover missed ID rows. Browser test on the supplied images: roughly 4.0s and 2.9s, repeated images 0-0.01s; all 12 rows reached review. Six dates and one ID needed correction in that browser run. Times depend on device and initial OCR asset download. The retired Worker returns LOCAL_OCR_ONLY and has no AI binding.


Live GitHub Pages verification: pasted the Dec 8/9 screenshot with Ctrl+V; six review rows appeared in chronological order. Network inspection during reading showed only the workspace clock request, no extraction/AI request. The unclear ID failed browser form validation, and no test orders were saved. Repeated nonempty OCR IDs are excluded even when they still need correction.


Date autofill update (2026-12-13): unclear right-column day digits receive a targeted numeric OCR pass. Successfully read time remains populated even when the date needs correction; incomplete timestamps cannot be saved. Removed verbose Reading notes from review. Browser verification on supplied six-row Dec 7/8 screenshot: all six dates/times correct in 4.7 seconds; two order IDs still required correction. No claim of perfect OCR accuracy. Retry, retention, task-date and processed-order regression tests passed.

Enhanced OCR (2026-12-13): preserve the original full-image reading for titles, and use locally vendored Pica 9.0.1 Lanczos3 resizing plus two contrast thresholds for detail crops. A lazily loaded free Tesseract legacy engine (official tessdata pinned to ced78752cc61322fb554c280d13360b35b8684e4, separate browser cache) retries unclear IDs and dates. Only matching valid readings replace uncertain fields; no digit substitution or invented dates. First use downloads the detail model; subsequent uses cache it. No screenshot upload or paid AI. Review reports total detected, outside retention, duplicate and eligible counts explicitly. Browser tests on three supplied images: 18 rows, all 18 dates/times, 17 exact IDs; the remaining old-image ID stays visibly flagged for correction. Latest six-row screenshot: all six IDs and dates/times correct; about 5.3 seconds with model cached. Product titles remain OCR text requiring review.
