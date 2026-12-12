# City of Trader Task Manager

Live: https://operationrecord1.github.io/task-manager/

A login-only eBay operations workspace with six sequential daily tasks: Tracking, Refund, Order process, Customer handle, Automation, and Sheet update.

## Daily use

1. Sign in with the provisioned City of Trader account. Public signup is disabled.
2. Select **Mark present**. Attendance is stamped by Postgres and grouped by Asia/Dhaka date, once per day.
3. Select **Upload screenshot**, choose a clear eBay screenshot, review extracted fields, and save new orders.
4. Open an order with **Update** to mark tracking Updated, processing state, refund state, customer follow-up, and notes.
5. Complete each daily task in order. Pending orders prevent completing their corresponding task. Automation and Sheet update are manual review checklists; no Google Sheets connection is used.

## Architecture

- GitHub Pages serves the static HTML, CSS and JavaScript.
- Supabase Auth handles password login; a workspace membership allowlist protects all records using RLS.
- Supabase Postgres stores orders, server-stamped attendance, daily task completion, screenshot metadata, and an append-only activity log.
- Supabase Storage keeps screenshots in a private bucket, accessible through short-lived signed URLs.
- Supabase Realtime refreshes the workspace across open sessions. A reconnect fallback refreshes every 30 seconds.
- Cloudflare Worker `cityoftrader-task-manager` authenticates Supabase sessions and workspace membership before invoking Workers AI `@cf/qwen/qwen3.8-27b` for screenshot extraction.

## Data integrity

- Unique `(user_id, order_number)` constraints prevent duplicates, including concurrent imports.
- Import review flags existing order numbers, differing product titles, and repeats within the screenshot. Existing orders are never overwritten by import.
- Tracking is a status-only workflow: Pending or Updated. A tracking number and carrier are not required.
- Screenshot order date/time and ship-by date are stored separately. The import review explicitly asks for the order year when screenshots omit it, defaulting visibly to the current Dhaka year. Confirm that year before saving. PST/PDT is preserved and converted only for chronological comparison. Invalid or incomplete timestamps cannot be imported. Item price and order total are separate fields.
- Orders and CSV exports are sorted oldest first by source timestamp, with numbered table rows. Records without a complete timestamp appear last.
- Browser OCR reads order-number crops separately. Large screenshots are split into sections of two detected orders. Transient extraction failures retry up to three times per section, and a Retry button resumes completed sections while the import dialog remains open. Refreshing the page clears this temporary progress.
- Optimistic version checks prevent silently overwriting a concurrent edit.
- Attendance timestamps and task dates come from the server, not the browser clock.
- Order IDs are immutable after creation. Multiple items within one eBay order are combined in the product field.
- CSV exports escape formula-leading values.

## Scope

This is a single-account workspace. It does not distinguish employees sharing that account. It records eBay work; it does not issue refunds, purchase shipping labels, send customer messages, or update eBay itself. There is no eBay API or Google Sheets integration. Screenshot recognition requires review and may miss information that is cropped, unclear, or not visible. Small usernames can be ambiguous even when order IDs and timestamps are correct. Missing orders cannot be inferred from screenshots that do not contain them.

The website is hosted on GitHub's provided domain. Hosting and AI/database services remain subject to the connected accounts' plans and usage limits.

## Deployment

Pages deploys from `main` / repository root. No frontend build is required. `index.html` pins Supabase JS to `2.120.0`.

The Cloudflare Worker is deployed separately from `worker.js`, with an `AI` Workers AI binding, compatibility date `2026-12-12`, and logs/traces enabled. No service-role key or account password belongs in source code. The frontend publishable key is intentionally public; RLS enforces access.

`status-and-dates.sql` is the follow-up migration for status-only tracking and source dates. `schema.sql` is the deployed initial schema, applied as migration `task_manager_core`. It assumes the authorized account was provisioned in Supabase Auth before migration. Do not reapply it to an initialized database. Future schema changes should be additive migrations.

## Validation

Verified password login, disabled signup, authenticated table access, anonymous data/extraction rejection, input validation, screenshot extraction of two synthetic eBay orders, and server-side attendance/duplicate/tracking/task-sequence/version/audit constraints in a rolled-back transaction. Browser checks cover desktop and mobile login/dashboard plus the screenshot review workflow.
