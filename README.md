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
2. In SQL Editor, run all of `supabase/schema.sql`.
3. Open `config.js` and paste the existing project's **public anon/publishable key**. Keep the URL already set to the Garage project.
4. Never paste a `service_role` or secret key into `config.js`.
5. Publish the repository with GitHub Pages (Settings → Pages → Deploy from branch → main → /(root)).
6. Open the Pages URL, create the secretary login and set up the Houston Court workspace.

## Security
Tables use association ownership and RLS. The first account creating an association becomes its owner. Do not share the account password. Use a public anon/publishable key only; database access is controlled by RLS.

## Current scope
This initial release includes the core secretary workflows. Advanced minutes approval, private document uploads, detailed legal/welfare case files, export packs and role delegation are planned follow-on modules.

## Licence
MIT. See [LICENSE](LICENSE).