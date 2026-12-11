-- ============================================================================
-- Class study site: database setup
-- Paste this whole file into Supabase > SQL Editor > New query, then press Run.
-- It is safe to run again later (it never deletes student data).
--
-- What it stores: a nickname, a scrambled (bcrypt) passphrase, and study progress.
-- No email, no real names. The website can only call the functions below;
-- it can't read or change the tables directly.
-- ============================================================================

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- ---------- tables ----------
create table if not exists public.site_settings (
  id int primary key default 1 check (id = 1),
  class_code_hash text,
  updated_at timestamptz not null default now()
);
insert into public.site_settings (id) values (1) on conflict (id) do nothing;

create table if not exists public.students (
  id uuid primary key default gen_random_uuid(),
  nick text not null,
  nick_key text not null unique,
  pass_hash text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.sessions (
  token_hash text primary key,
  student_id uuid not null references public.students(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '120 days'
);

create table if not exists public.progress (
  student_id uuid not null references public.students(id) on delete cascade,
  course_id text not null,
  data jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (student_id, course_id)
);

create table if not exists public.attempts (
  id bigint generated always as identity primary key,
  kind text not null,
  key text not null,
  at timestamptz not null default now()
);
create index if not exists attempts_lookup on public.attempts (kind, key, at);

-- Lock every table: row-level security on with no policies, and no direct access.
alter table public.site_settings enable row level security;
alter table public.students      enable row level security;
alter table public.sessions      enable row level security;
alter table public.progress      enable row level security;
alter table public.attempts      enable row level security;
revoke all on public.site_settings, public.students, public.sessions, public.progress, public.attempts
  from public, anon, authenticated;

-- ---------- helpers (not callable from the website) ----------
create or replace function public._norm_nick(p text) returns text
language sql immutable set search_path = public as $$
  select lower(regexp_replace(trim(coalesce(p, '')), '\s+', ' ', 'g'))
$$;

create or replace function public._norm_pass(p text) returns text
language sql immutable set search_path = public as $$
  select array_to_string(array_remove(regexp_split_to_array(lower(trim(coalesce(p, ''))), '[\s,._-]+'), ''), '-')
$$;

create or replace function public._sha(p text) returns text
language sql immutable set search_path = public, extensions as $$
  select encode(extensions.digest(p, 'sha256'), 'hex')
$$;

create or replace function public._too_many(p_kind text, p_key text, p_limit int, p_minutes int) returns boolean
language sql stable set search_path = public as $$
  select count(*) >= p_limit from public.attempts
  where kind = p_kind and key = p_key and at > now() - make_interval(mins => p_minutes)
$$;

create or replace function public._fail(p_kind text, p_key text) returns void
language sql set search_path = public as $$
  insert into public.attempts (kind, key) values (p_kind, p_key);
  delete from public.attempts where at < now() - interval '1 day';
$$;

create or replace function public._code_ok(p_code text) returns boolean
language plpgsql stable set search_path = public, extensions as $$
declare h text;
begin
  select class_code_hash into h from public.site_settings where id = 1;
  if h is null then raise exception 'not_ready'; end if;
  return extensions.crypt(upper(trim(coalesce(p_code, ''))), h) = h;
end $$;

create or replace function public._new_session(p_student uuid) returns text
language plpgsql set search_path = public, extensions as $$
declare tok text := encode(extensions.gen_random_bytes(32), 'hex');
begin
  delete from public.sessions where expires_at < now();
  insert into public.sessions (token_hash, student_id) values (public._sha(tok), p_student);
  return tok;
end $$;

create or replace function public._student(p_token text) returns uuid
language sql stable set search_path = public as $$
  select student_id from public.sessions
  where token_hash = public._sha(coalesce(p_token, '')) and expires_at > now()
$$;

create or replace function public._make_pass() returns text
language plpgsql volatile set search_path = public, extensions as $$
declare
  w text[] := string_to_array('amber anchor apple arrow aspen atlas autumn badge bagel bamboo banjo barley basil beacon beaver berry birch bison blanket blossom bongo border bottle breeze brick bridge bronze brook bubble bucket buffalo bunny butter button cabin cactus camera camel candle canoe canyon carbon cargo carpet carrot castle cedar cello chalk cherry chess chili cider cinema circle citrus clover cobalt cocoa comet compass copper coral cotton cougar crane crayon cricket crystal cupcake curtain cycle dahlia daisy delta denim desert diamond dingo dolphin domino donut dragon drift drum eagle echo eclipse elbow ember emerald engine falcon feather fennel ferry fiddle field finch fjord flame flute forest fossil galaxy garden garnet gecko geyser ginger glacier globe goose granite grape gravel guitar hammer harbor harp hazel hedge helmet heron hickory honey horizon husky igloo island ivory jacket jaguar jasmine jelly jigsaw jungle kayak kettle kiwi koala ladder lagoon lantern laser lemon lentil lily linen lizard llama lobster locket lotus lunar lynx magnet mango maple marble meadow melon meteor mint mitten mocha moose mosaic moss muffin nectar needle nickel noodle nutmeg oasis ocean olive onion opal orbit orchid otter paddle panda papaya parrot pebble pecan pelican pepper piano pickle pigeon pillow pine pixel planet plum pocket polar pony poppy potato prism pumpkin puzzle quartz quill quiet rabbit radar radish raven reef ribbon river robin rocket ruby saddle saffron salmon sandal satin scarf sequoia shadow shell sierra silver skate sketch sleet sloth snow socket sonar spark sparrow spruce squid stone storm sugar summit sunset swan tango teapot temple thistle thunder tiger timber toast topaz torch toucan tractor trail tulip tundra turnip turtle tuxedo umbrella valley velvet violet volcano waffle walnut walrus wave willow window winter wizard wombat yarrow zebra zephyr zinc', ' ');
  b bytea := extensions.gen_random_bytes(8);
  out text[] := '{}';
  i int;
begin
  for i in 0..3 loop
    out := out || w[1 + ((get_byte(b, i * 2) * 256 + get_byte(b, i * 2 + 1)) % array_length(w, 1))];
  end loop;
  return array_to_string(out, '-');
end $$;

-- ---------- what the website can call ----------

-- Step 1 of joining: is the class code right?
create or replace function public.check_class_code(p_code text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
begin
  if public._too_many('code', 'all', 30, 10) then return null; end if;   -- null = too many tries
  if public._code_ok(p_code) then return true; end if;
  perform public._fail('code', 'all');
  return false;
end $$;

-- Step 2: is a nickname free?
create or replace function public.nick_free(p_nick text) returns boolean
language sql stable security definer set search_path = public as $$
  select not exists (select 1 from public.students where nick_key = public._norm_nick(p_nick))
$$;

-- Step 3: make the account and sign in.
create or replace function public.join_class(p_code text, p_nick text, p_pass text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare
  n text := regexp_replace(trim(coalesce(p_nick, '')), '\s+', ' ', 'g');
  pw text := public._norm_pass(p_pass);
  sid uuid;
begin
  -- expected problems come back as {"error": ...} instead of an exception, so the record of a
  -- failed try is kept (an exception would undo it and switch off the lockout)
  if public._too_many('code', 'all', 30, 10) then return json_build_object('error', 'too_many'); end if;
  if not public._code_ok(p_code) then perform public._fail('code', 'all'); return json_build_object('error', 'bad_code'); end if;
  if length(n) < 3 or length(n) > 20 or n !~ '^[A-Za-z0-9 _-]+$' then return json_build_object('error', 'bad_nick'); end if;
  if array_length(string_to_array(pw, '-'), 1) < 4 or length(pw) < 16 then return json_build_object('error', 'weak_pass'); end if;
  begin
    insert into public.students (nick, nick_key, pass_hash)
    values (n, public._norm_nick(n), extensions.crypt(pw, extensions.gen_salt('bf', 10)))
    returning id into sid;
  exception when unique_violation then
    return json_build_object('error', 'nick_taken');
  end;
  return json_build_object('token', public._new_session(sid), 'nick', n);
end $$;

create or replace function public.sign_in(p_nick text, p_pass text) returns json
language plpgsql security definer set search_path = public, extensions as $$
declare
  k text := public._norm_nick(p_nick);
  s public.students;
begin
  if public._too_many('signin', k, 5, 5) then return json_build_object('error', 'too_many'); end if;
  select * into s from public.students where nick_key = k;
  if s.id is null or extensions.crypt(public._norm_pass(p_pass), s.pass_hash) <> s.pass_hash then
    perform public._fail('signin', k);
    return json_build_object('error', 'no_match');
  end if;
  return json_build_object('token', public._new_session(s.id), 'nick', s.nick);
end $$;

create or replace function public.whoami(p_token text) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object('nick', s.nick) from public.students s where s.id = public._student(p_token)
$$;

create or replace function public.sign_out(p_token text) returns void
language sql security definer set search_path = public as $$
  delete from public.sessions where token_hash = public._sha(coalesce(p_token, ''))
$$;

create or replace function public.delete_account(p_token text) returns void
language plpgsql security definer set search_path = public as $$
declare sid uuid := public._student(p_token);
begin
  if sid is null then raise exception 'signed_out'; end if;
  delete from public.students where id = sid;   -- sessions and progress go with it
end $$;

create or replace function public.load_progress(p_token text, p_course text) returns json
language plpgsql stable security definer set search_path = public as $$
declare sid uuid := public._student(p_token); r public.progress;
begin
  if sid is null then raise exception 'signed_out'; end if;
  select * into r from public.progress where student_id = sid and course_id = p_course;
  if r.student_id is null then return null; end if;
  return json_build_object('data', r.data, 'updated_at', r.updated_at);
end $$;

create or replace function public.save_progress(p_token text, p_course text, p_data jsonb) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare sid uuid := public._student(p_token); t timestamptz := clock_timestamp();
begin
  if sid is null then raise exception 'signed_out'; end if;
  if p_course !~ '^[a-z0-9]{1,8}$' then raise exception 'bad_course'; end if;
  if jsonb_typeof(p_data) <> 'object' or octet_length(p_data::text) > 500000 then raise exception 'too_big'; end if;
  insert into public.progress (student_id, course_id, data, updated_at) values (sid, p_course, p_data, t)
  on conflict (student_id, course_id) do update set data = excluded.data, updated_at = t;
  return t;
end $$;

-- Used by the site's setup check.
create or replace function public.site_ready() returns boolean
language sql stable security definer set search_path = public as $$
  select class_code_hash is not null from public.site_settings where id = 1
$$;

-- ---------- teacher commands (only from this SQL Editor, never from the website) ----------
-- Set or change the class code:      select set_class_code('NEW-CODE');
create or replace function public.set_class_code(p_code text) returns text
language plpgsql security definer set search_path = public, extensions as $$
begin
  if length(trim(coalesce(p_code, ''))) < 6 then raise exception 'Use a class code of at least 6 characters'; end if;
  update public.site_settings set class_code_hash = extensions.crypt(upper(trim(p_code)), extensions.gen_salt('bf', 10)), updated_at = now() where id = 1;
  return 'Class code set. Students join with: ' || upper(trim(p_code));
end $$;

-- New passphrase for a student who forgot theirs:   select reset_passphrase('their nickname');
create or replace function public.reset_passphrase(p_nick text) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare pw text := public._make_pass(); sid uuid;
begin
  update public.students set pass_hash = extensions.crypt(pw, extensions.gen_salt('bf', 10))
  where nick_key = public._norm_nick(p_nick) returning id into sid;
  if sid is null then raise exception 'No student with that nickname'; end if;
  delete from public.sessions where student_id = sid;
  delete from public.attempts where kind = 'signin' and key = public._norm_nick(p_nick);
  return 'New passphrase: ' || pw;
end $$;

-- See every nickname:              select * from list_students();
create or replace function public.list_students() returns table (nickname text, joined date, last_studied date)
language sql stable security definer set search_path = public as $$
  select s.nick, s.created_at::date, max(p.updated_at)::date
  from public.students s left join public.progress p on p.student_id = s.id
  group by s.id order by s.nick_key
$$;

-- Remove a student and their progress:   select remove_student('their nickname');
create or replace function public.remove_student(p_nick text) returns text
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  delete from public.students where nick_key = public._norm_nick(p_nick);
  get diagnostics n = row_count;
  if n = 0 then raise exception 'No student with that nickname'; end if;
  return 'Removed';
end $$;

-- ---------- who may call what ----------
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.check_class_code(text), public.nick_free(text), public.join_class(text, text, text),
  public.sign_in(text, text), public.whoami(text), public.sign_out(text), public.delete_account(text),
  public.load_progress(text, text), public.save_progress(text, text, jsonb), public.site_ready()
to anon;

select 'Setup done. Now run:  select set_class_code(''YOUR-CODE'');' as next_step;
