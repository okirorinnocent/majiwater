-- Maji Watch: run this whole file in Supabase > SQL Editor. Safe to rerun: it resets the Maji Watch tables first.
drop view if exists sub_county_summary;
drop table if exists quality_readings, reports, officials, water_points cascade;
drop function if exists is_official() cascade;
drop function if exists sync_point_status() cascade;

create table water_points (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  type text not null default 'borehole' check (type in ('borehole','protected_spring','tap','well')),
  village text,
  sub_county text,
  lat double precision not null,
  lng double precision not null,
  status text not null default 'working' check (status in ('working','reported','broken')),
  last_checked timestamptz default now()
);

create table reports (
  id uuid primary key default gen_random_uuid(),
  water_point_id uuid not null references water_points(id) on delete cascade,
  issue_type text not null check (issue_type in ('broken','dry','contaminated','other')),
  note text check (char_length(note) <= 500),
  photo_url text,
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);

create table quality_readings (
  id uuid primary key default gen_random_uuid(),
  water_point_id uuid not null references water_points(id) on delete cascade,
  ph numeric(4,2),
  turbidity numeric(6,2),
  read_on date not null default current_date
);

create table officials (user_id uuid primary key references auth.users(id) on delete cascade);

create function is_official() returns boolean
language sql security definer stable set search_path = public
as $$ select exists (select 1 from officials where user_id = auth.uid()) $$;

-- Keeps water_points.status in sync with reports (runs with owner rights, so the public never edits points)
create function sync_point_status() returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    update water_points
       set status = case when new.issue_type = 'contaminated' then 'reported' else 'broken' end
     where id = new.water_point_id;
  elsif tg_op = 'UPDATE' and new.resolved_at is not null and old.resolved_at is null then
    update water_points set status = 'working', last_checked = now() where id = new.water_point_id;
  end if;
  return new;
end $$;

create trigger reports_sync after insert or update on reports
for each row execute function sync_point_status();

-- Row level security
alter table water_points enable row level security;
alter table reports enable row level security;
alter table quality_readings enable row level security;
alter table officials enable row level security;

create policy "anyone reads points" on water_points for select using (true);
create policy "officials manage points" on water_points for all using (is_official()) with check (is_official());

create policy "anyone files a report" on reports for insert to anon, authenticated
  with check (resolved_at is null);
create policy "officials read reports" on reports for select using (is_official());
create policy "officials resolve reports" on reports for update using (is_official()) with check (is_official());

create policy "anyone reads readings" on quality_readings for select using (true);
create policy "officials add readings" on quality_readings for insert with check (is_official());

create policy "officials see own row" on officials for select using (user_id = auth.uid());

-- Photo bucket
insert into storage.buckets (id, name, public) values ('report-photos', 'report-photos', true)
on conflict (id) do nothing;
drop policy if exists "anyone uploads report photos" on storage.objects;
create policy "anyone uploads report photos" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'report-photos');

-- Summary for your RStudio analysis (query with RPostgres or export as CSV)
create view sub_county_summary as
select w.sub_county,
       count(distinct w.id) as points,
       count(r.id) as reports,
       round(avg(extract(epoch from (coalesce(r.resolved_at, now()) - r.created_at)) / 86400)::numeric, 1) as avg_days_down
from water_points w left join reports r on r.water_point_id = w.id
group by w.sub_county;

-- Sample data so the map is not empty (delete once you load your QGIS data)
insert into water_points (name, type, village, sub_county, lat, lng, status) values
 ('Nyamitanga borehole','borehole','Nyamitanga','Nyamitanga',-0.6102,30.6479,'working'),
 ('Kakoba spring','protected_spring','Kakoba','Kakoba',-0.6213,30.6561,'broken'),
 ('Ruharo tap stand','tap','Ruharo','Ruharo',-0.5988,30.6612,'working'),
 ('Biharwe well','well','Biharwe','Biharwe',-0.6420,30.6700,'working');

-- Make yourself an official AFTER creating your user in Authentication > Users:
-- insert into officials (user_id) select id from auth.users where email = 'you@example.com';
