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

-- No policies: clients only write through record_card() and read through the leaderboard view,
-- so card ids stay private and only the browser that made a card can update it.
alter table public.cards enable row level security;
revoke all on public.cards from anon, authenticated;

-- A card keeps the name it was first recorded under, so rejoining under another name can't move its credit.
create or replace function public.record_card(
    card_id uuid,
    card_player_name text,
    card_room_code text,
    card_squares_marked int,
    card_bingo_count int
) returns void
language sql
security definer
set search_path = ''
as $$
    insert into public.cards (id, player_name, room_code, squares_marked, bingo_count)
    values (card_id, btrim(card_player_name), card_room_code, card_squares_marked, card_bingo_count)
    on conflict (id) do update set
        room_code = excluded.room_code,
        squares_marked = excluded.squares_marked,
        bingo_count = excluded.bingo_count,
        updated_at = now();
$$;

revoke all on function public.record_card(uuid, text, text, int, int) from public;
grant execute on function public.record_card(uuid, text, text, int, int) to anon, authenticated;

-- Players are grouped by name (case-insensitive). A card counts as a game once a square is marked.
-- Runs with the owner's rights (not security_invoker) because clients can't read public.cards directly.
create or replace view public.leaderboard as
select
    lower(player_name) as player_key,
    (array_agg(player_name order by updated_at desc))[1] as player_name,
    count(*)::int as games_played,
    sum(bingo_count)::int as total_bingos,
    round(sum(bingo_count)::numeric / count(*), 2)::float8 as avg_bingos
from public.cards
where squares_marked > 0
group by lower(player_name);

revoke all on public.leaderboard from anon, authenticated;
grant select on public.leaderboard to anon, authenticated;
