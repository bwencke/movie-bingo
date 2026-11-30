-- One row per bingo card played in a watch party; feeds the all-time leaderboard.
create table if not exists public.cards (
    id uuid primary key,
    player_name text not null check (char_length(btrim(player_name)) between 1 and 24),
    room_code text not null,
    squares_marked smallint not null default 0 check (squares_marked between 0 and 24),
    bingo_count smallint not null default 0 check (bingo_count between 0 and 12),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

alter table public.cards enable row level security;

create policy "Anyone can read cards" on public.cards
    for select to anon, authenticated using (true);
create policy "Anyone can record a card" on public.cards
    for insert to anon, authenticated with check (true);
create policy "Anyone can update a card" on public.cards
    for update to anon, authenticated using (true) with check (true);

grant select, insert, update on public.cards to anon, authenticated;

-- Players are grouped by name (case-insensitive). A card counts as a game once a square is marked.
create or replace view public.leaderboard with (security_invoker = true) as
select
    lower(btrim(player_name)) as player_key,
    (array_agg(btrim(player_name) order by updated_at desc))[1] as player_name,
    count(*)::int as games_played,
    sum(bingo_count)::int as total_bingos,
    round(sum(bingo_count)::numeric / count(*), 2)::float8 as avg_bingos
from public.cards
where squares_marked > 0
group by lower(btrim(player_name));

grant select on public.leaderboard to anon, authenticated;
