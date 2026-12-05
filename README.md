# PesaLog Cloud portal V9.12
V9.12: **More > Customer SMS sender**. Choose which phone sends every customer SMS (and which SIM, and what happens if that phone is offline). Saved in the `sms_route` table; the phones read it at every sync. Run `supabase_v9_12_sms_route.sql` once in the Supabase SQL Editor first (needs app V9.15.1 or newer on the phones).
Deploy: copy `index.html` and `.github/workflows/pages.yml` into the PesaLog-Cloud repo and push to `main`.
Only index.html is published (the workflow recomputes the Content-Security-Policy script hash on every deploy).
Login is kept in the tab only unless "Stay logged in" is ticked; Log out also ends the session on the server.
One login per phone: see supabase_v9_06b_lock_down.sql (run only after both phones are linked and signed in) and supabase_v9_06c_rollback.sql (undo).
