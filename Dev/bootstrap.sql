-- Minimal Supabase interfaces for the isolated loopback development database.
create schema auth;
create schema storage;
create role anon;
create role authenticated;
create role service_role;
create table auth.users(id uuid primary key default gen_random_uuid());
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
create table storage.objects(bucket_id text,name text,created_at timestamptz default now(),primary key(bucket_id,name));
create table auth.dev_sessions(token uuid primary key default gen_random_uuid(),user_id uuid references auth.users on delete cascade,expires timestamptz default now()+interval '7 days');
create table auth.dev_photos(name text primary key,jpeg bytea,signature uuid default gen_random_uuid());
