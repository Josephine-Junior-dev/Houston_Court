# CourtDesk — Houston Court Digital Secretariat

A mobile-first records and finance workspace for Houston Court, Mulinge Scheme.

## Features
- Email/password authentication through the existing Garage Operations Supabase project.
- Association workspace and member register (add, edit, archive, search).
- Contributions/payments with receipt numbers, printable receipts and WhatsApp share.
- Expense register, meeting records and correspondence register.
- Dashboard totals, member statements and responsive phone layout.
- Row Level Security (RLS) keeps association records private.

## Setup
1. Open the existing Garage Operations Supabase project.
2. Run `supabase/schema.sql` if the CourtDesk tables have not already been created.
3. Open `supabase/two_user_security.sql` and replace its two placeholder UUIDs with the existing Josephine and Kim Auth user IDs from Supabase → Authentication → Users. Run the migration to allow only those two accounts and share the existing workspace.
4. Keep the existing public anon/publishable key in `config.js`. Never put a `service_role` or secret key in browser files.
5. Publish the repository with GitHub Pages (Settings → Pages → Deploy from branch → main → /(root)).
6. Both authorised users sign in with their existing email and password.

## Security
The two-user migration adds a database allowlist and workspace access map. RLS permits only Josephine and Kim to read or change Houston Court records. The frontend is sign-in-only. Do not disable project-wide signups in Supabase because this Garage Operations project is shared with other apps; other new accounts are denied access to CourtDesk by its database allowlist. National ID is masked in member lists and entered as a password-type field; phone numbers are masked in lists and statements. Do not put private member data or service-role keys in GitHub. The Supabase project owner can still access database contents through the dashboard/SQL Editor, so this is application-level access control, not protection from the project owner.

## Current scope
This initial release includes the core secretary workflows. Advanced minutes approval, private document uploads, detailed legal/welfare case files, export packs and role delegation are planned follow-on modules.

## Licence
MIT. See [LICENSE](LICENSE).