-- Chess Arena: account profiles, multiplayer games and Elo ratings.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 username text unique not null check (username ~ '^[a-z0-9_]{3,20}$'),
 display_name text not null default 'Player',
 role text not null default 'student' check (role in ('student','parent','teacher','admin')),
 bio text not null default '',
 avatar_url text,
 rating_bullet integer not null default 1200,
 rating_blitz integer not null default 1200,
 rating_rapid integer not null default 1200,
 games_played integer not null default 0,
 wins integer not null default 0,
 losses integer not null default 0,
 draws integer not null default 0,
 created_at timestamptz not null default now()
);

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path=public
as $$
declare uname text; chosen_role text;
begin
 uname:=lower(coalesce(new.raw_user_meta_data->>'username',split_part(new.email,'@',1)));
 uname:=regexp_replace(uname,'[^a-z0-9_]','','g');
 if length(uname)<3 then uname:='player_'||substr(new.id::text,1,8); end if;
 chosen_role:=coalesce(new.raw_user_meta_data->>'role','student');
 if chosen_role not in ('student','parent','teacher') then chosen_role:='student'; end if;
 insert into public.profiles(id,username,display_name,role)
 values(new.id,uname,coalesce(new.raw_user_meta_data->>'display_name',uname),chosen_role)
 on conflict(id) do nothing;
 return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute procedure public.handle_new_user();

create table if not exists public.chess_games (
 id uuid primary key default gen_random_uuid(),
 room_code text unique not null,
 status text not null default 'waiting' check(status in ('waiting','playing','finished')),
 variant text not null default 'standard',
 time_control text not null default '10+5',
 mode text not null default 'casual' check(mode in ('casual','rated')),
 speed_type text not null default 'real_time',
 preferred_side text not null default 'random',
 white_user_id uuid references public.profiles(id),
 black_user_id uuid references public.profiles(id),
 white_name text, black_name text,
 fen text not null default 'start', pgn text not null default '', turn text not null default 'w',
 result text check(result in ('white','black','draw')),
 rating_applied boolean not null default false,
 updated_at timestamptz not null default now(), created_at timestamptz not null default now()
);
alter table public.chess_games add column if not exists white_user_id uuid references public.profiles(id);
alter table public.chess_games add column if not exists black_user_id uuid references public.profiles(id);
alter table public.chess_games add column if not exists result text;
alter table public.chess_games add column if not exists rating_applied boolean not null default false;
create index if not exists chess_games_status_created_idx on public.chess_games(status,created_at desc);
create index if not exists chess_games_white_user_idx on public.chess_games(white_user_id,updated_at desc);
create index if not exists chess_games_black_user_idx on public.chess_games(black_user_id,updated_at desc);

create table if not exists public.rating_history (
 id bigint generated always as identity primary key,
 game_id uuid not null references public.chess_games(id) on delete cascade,
 user_id uuid not null references public.profiles(id) on delete cascade,
 pool text not null check(pool in ('bullet','blitz','rapid')),
 old_rating integer not null, new_rating integer not null, change integer not null,
 created_at timestamptz not null default now(),
 unique(game_id,user_id,pool)
);

alter table public.profiles enable row level security;
alter table public.chess_games enable row level security;
alter table public.rating_history enable row level security;
grant usage on schema public to authenticated;
grant select on public.profiles to anon, authenticated;
grant update(display_name,bio,avatar_url) on public.profiles to authenticated;
grant select,insert,update,delete on public.chess_games to authenticated;
grant select on public.rating_history to authenticated;

drop policy if exists "Anyone can read open chess games" on public.chess_games;
drop policy if exists "Anyone can create chess games" on public.chess_games;
drop policy if exists "Players can update chess games" on public.chess_games;
drop policy if exists "Players can cancel chess games" on public.chess_games;
drop policy if exists "Profiles are publicly viewable" on public.profiles;
drop policy if exists "Users update own profile" on public.profiles;
drop policy if exists "Authenticated users create games" on public.chess_games;
drop policy if exists "Players read their games and open lobby" on public.chess_games;
drop policy if exists "Players update their games" on public.chess_games;
drop policy if exists "Players read rating history" on public.rating_history;

create policy "Profiles are publicly viewable" on public.profiles for select to anon, authenticated using(true);
create policy "Users update own profile" on public.profiles for update to authenticated using(auth.uid()=id) with check(auth.uid()=id);
create policy "Authenticated users create games" on public.chess_games for insert to authenticated with check(auth.uid()=white_user_id or auth.uid()=black_user_id);
create policy "Players read their games and open lobby" on public.chess_games for select to authenticated using(status='waiting' or auth.uid()=white_user_id or auth.uid()=black_user_id);
create policy "Players update their games" on public.chess_games for update to authenticated using(status='waiting' or auth.uid()=white_user_id or auth.uid()=black_user_id) with check(auth.uid()=white_user_id or auth.uid()=black_user_id);
create policy "Players read rating history" on public.rating_history for select to authenticated using(auth.uid()=user_id);

create or replace function public.record_chess_result(p_game_id uuid,p_result text)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare g public.chess_games%rowtype; w public.profiles%rowtype; b public.profiles%rowtype;
 pool text; rw integer; rb integer; sw numeric; sb numeric; nw integer; nb integer;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 if p_result not in ('white','black','draw') then raise exception 'Invalid result'; end if;
 select * into g from public.chess_games where id=p_game_id for update;
 if not found then raise exception 'Game not found'; end if;
 if auth.uid() not in (g.white_user_id,g.black_user_id) then raise exception 'Only players can submit this result'; end if;
 if g.mode<>'rated' then raise exception 'Casual games do not affect ratings'; end if;
 if g.rating_applied then return jsonb_build_object('message','Rating already applied'); end if;
 if g.white_user_id is null or g.black_user_id is null or g.white_user_id=g.black_user_id then raise exception 'Both players must be signed in'; end if;
 select * into w from public.profiles where id=g.white_user_id for update;
 select * into b from public.profiles where id=g.black_user_id for update;
 pool:=case when split_part(g.time_control,'+',1)::int<=2 then 'bullet' when split_part(g.time_control,'+',1)::int<=10 then 'blitz' else 'rapid' end;
 rw:=case pool when 'bullet' then w.rating_bullet when 'blitz' then w.rating_blitz else w.rating_rapid end;
 rb:=case pool when 'bullet' then b.rating_bullet when 'blitz' then b.rating_blitz else b.rating_rapid end;
 sw:=case p_result when 'white' then 1 when 'draw' then 0.5 else 0 end; sb:=1-sw;
 nw:=round(rw+32*(sw-1/(1+power(10::numeric,(rb-rw)/400.0)))); nb:=round(rb+32*(sb-1/(1+power(10::numeric,(rw-rb)/400.0))));
 if pool='bullet' then
 update public.profiles set rating_bullet=nw,games_played=games_played+1,wins=wins+(case when p_result='white' then 1 else 0 end),losses=losses+(case when p_result='black' then 1 else 0 end),draws=draws+(case when p_result='draw' then 1 else 0 end) where id=w.id;
 update public.profiles set rating_bullet=nb,games_played=games_played+1,wins=wins+(case when p_result='black' then 1 else 0 end),losses=losses+(case when p_result='white' then 1 else 0 end),draws=draws+(case when p_result='draw' then 1 else 0 end) where id=b.id;
 elsif pool='blitz' then
 update public.profiles set rating_blitz=nw,games_played=games_played+1,wins=wins+(case when p_result='white' then 1 else 0 end),losses=losses+(case when p_result='black' then 1 else 0 end),draws=draws+(case when p_result='draw' then 1 else 0 end) where id=w.id;
 update public.profiles set rating_blitz=nb,games_played=games_played+1,wins=wins+(case when p_result='black' then 1 else 0 end),losses=losses+(case when p_result='white' then 1 else 0 end),draws=draws+(case when p_result='draw' then 1 else 0 end) where id=b.id;
 else
 update public.profiles set rating_rapid=nw,games_played=games_played+1,wins=wins+(case when p_result='white' then 1 else 0 end),losses=losses+(case when p_result='black' then 1 else 0 end),draws=draws+(case when p_result='draw' then 1 else 0 end) where id=w.id;
 update public.profiles set rating_rapid=nb,games_played=games_played+1,wins=wins+(case when p_result='black' then 1 else 0 end),losses=losses+(case when p_result='white' then 1 else 0 end),draws=draws+(case when p_result='draw' then 1 else 0 end) where id=b.id;
 end if;
 insert into public.rating_history(game_id,user_id,pool,old_rating,new_rating,change) values(p_game_id,w.id,pool,rw,nw,nw-rw),(p_game_id,b.id,pool,rb,nb,nb-rb);
 update public.chess_games set result=p_result,rating_applied=true,status='finished' where id=p_game_id;
 return jsonb_build_object('message',pool||' ratings updated','pool',pool,'white_change',nw-rw,'black_change',nb-rb);
end $$;
revoke all on function public.record_chess_result(uuid,text) from public;
grant execute on function public.record_chess_result(uuid,text) to authenticated;

do $$ begin alter publication supabase_realtime add table public.chess_games; exception when duplicate_object then null; end $$;
