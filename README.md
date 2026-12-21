# Chess Arena — homepage + online multiplayer

## Supabase and Vercel setup (owner only)
1. Create a Supabase project.
2. In Supabase **Project Settings → API**, copy the **Project URL** and the **publishable key** (or legacy anon key). Never use the service_role/secret key in a browser.
3. In Vercel open **Project → Settings → Environment Variables** and add:
   - `VITE_SUPABASE_URL` = Supabase Project URL
   - `VITE_SUPABASE_ANON_KEY` = Supabase publishable/anon key
   Select Production and Preview as needed, save, then redeploy.
4. In Supabase **SQL Editor**, run the full `supabase/schema.sql` file.
5. Vercel build settings: Framework **Vite**, Build Command `npm run build`, Output Directory `dist`, Install Command `npm install`.
6. Redeploy. Visitors do not enter any Supabase keys or create accounts.

## Local dev
`npm install`; copy `.env.example` to `.env.local` and fill values; `npm run dev`.

## Important MVP/security notes
The database policies are intentionally permissive to make this early prototype straightforward to test. Before a public launch, replace them with authenticated room/player-token authorization, server-side move validation (RPC or Edge Function), atomic matchmaking, rate limits, and room expiry. Do not use a Supabase service_role key in the browser.

This initial project includes a homepage, quick-pair time controls, lobby listing, create-lobby flow, friend invite link, side selection, and realtime board updates. This is not yet a full Lichess clone: rated Elo, complete correspondence workflows, proper chess variant rules, notifications, fully synchronized authoritative clocks, rematch and robust reconnect are future work. Computer play is intentionally excluded.