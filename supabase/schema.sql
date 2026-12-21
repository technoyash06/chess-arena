-- Chess Arena MVP database setup. Run this whole script in Supabase SQL Editor.
create extension if not exists pgcrypto;

create table if not exists public.chess_games (
 id uuid primary key default gen_random_uuid(),
 room_code text unique not null,
 status text not null default 'waiting' check (status in ('waiting','playing','finished')),
 variant text not null default 'standard',
 time_control text not null default '10+5',
 mode text not null default 'casual',
 speed_type text not null default 'real_time',
 preferred_side text not null default 'random',
 white_name text, black_name text, white_token text, black_token text,
 fen text not null default 'start', pgn text not null default '', turn text not null default 'w',
 updated_at timestamptz not null default now(), created_at timestamptz not null default now()
);
create index if not exists chess_games_status_created_idx on public.chess_games(status,created_at desc);

-- Supabase Data API needs SQL privileges as well as RLS policies.
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.chess_games to anon, authenticated;

alter table public.chess_games enable row level security;
drop policy if exists "Anyone can read open chess games" on public.chess_games;
create policy "Anyone can read open chess games" on public.chess_games
 for select to anon, authenticated using (true);
drop policy if exists "Anyone can create chess games" on public.chess_games;
create policy "Anyone can create chess games" on public.chess_games
 for insert to anon, authenticated with check (true);
drop policy if exists "Players can update chess games" on public.chess_games;
create policy "Players can update chess games" on public.chess_games
 for update to anon, authenticated using (true) with check (true);
drop policy if exists "Players can cancel chess games" on public.chess_games;
create policy "Players can cancel chess games" on public.chess_games
 for delete to anon, authenticated using (true);

-- Enable realtime updates for game state.
do $$ begin
 alter publication supabase_realtime add table public.chess_games;
exception when duplicate_object then null;
end $$;
