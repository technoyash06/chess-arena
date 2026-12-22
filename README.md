# Chess Arena — accounts, profiles and ratings

## Supabase + Vercel
1. Vercel → Project → Settings → Environment Variables:
   - VITE_SUPABASE_URL = Supabase Project URL
   - VITE_SUPABASE_ANON_KEY = Supabase publishable key (or legacy anon key)
   Apply to Production and Preview. Config visibility is appropriate for the public client key.
2. Supabase → SQL Editor: run the entire updated `supabase/schema.sql`.
3. Vercel → Deployments: redeploy the latest commit.

## Included in this foundation
- Email/password registration and login through Supabase Auth.
- Student, parent and teacher/coach signup roles.
- Public player profile modal with username, display name, bio, Bullet/Blitz/Rapid ratings and record.
- Account controls in the site header; log in, create account and log out.
- Authenticated game creation/joining.
- Elo calculation function (K=32, initial 1200) and rating history table, separated into Bullet, Blitz and Rapid pools.
- Play / Learn / Practice / Classroom navigation foundation.

## Important limitations
This is an early platform foundation, not a finished Lichess or Chesslang replacement. Admin role assignment, password reset, OAuth, avatars, friends, tournaments, course authoring, interactive lesson player, puzzles, teacher classroom management and assignments are future work. The browser currently submits the game result to the Elo function; for a public competitive service, validate PGN and terminal result server-side before rating changes. Test with two separate accounts before launch.
