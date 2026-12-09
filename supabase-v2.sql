create or replace function public.sb_score(p_game uuid,p_points integer) returns jsonb language plpgsql security definer set search_path='' as $$
declare g public.sb_games%rowtype; a public.sb_attempts%rowtype; remaining integer; eligible integer;
begin
if not public.sb_is_host(p_game) then raise exception 'Accesso negato'; end if;
select * into g from public.sb_games where id=p_game for update;
if g.phase<>'answer' or g.winner_id is null or p_points not between 0 and 3 then raise exception 'Risposta non disponibile'; end if;
if ((p_points & 1)=1 and g.title_guessed) or ((p_points & 2)=2 and g.artist_guessed) then raise exception 'Punti gia assegnati'; end if;
select * into a from public.sb_attempts where game_id=p_game and song_number=g.current_song and player_id=g.winner_id and result='pending' for update;
if not found then raise exception 'Prenotazione non disponibile'; end if;
update public.sb_attempts set points=p_points,result='scored' where id=a.id;
if a.team_id is not null then update public.sb_teams set score=score+p_points where id=a.team_id; else update public.sb_players set score=score+p_points where id=a.player_id; end if;
g.title_guessed:=g.title_guessed or (p_points & 1)=1; g.artist_guessed:=g.artist_guessed or (p_points & 2)=2;
select count(*) into eligible from public.sb_players p where p.game_id=p_game and not p.excluded and not exists(select 1 from public.sb_attempts x where x.game_id=p_game and x.song_number=g.current_song and ((p.team_id is not null and x.team_id=p.team_id) or (p.team_id is null and x.player_id=p.id)));
update public.sb_games set title_guessed=g.title_guessed,artist_guessed=g.artist_guessed,winner_id=null,phase=case when (g.title_guessed and g.artist_guessed) or eligible=0 or g.time_remaining<=0 then 'result' else 'countdown' end,deadline=case when (g.title_guessed and g.artist_guessed) or eligible=0 or g.time_remaining<=0 then null else clock_timestamp()+interval '3 seconds' end where id=p_game;
insert into public.sb_history(game_id,event_type,details) values(p_game,'Risposta',jsonb_build_object('player',a.player_id,'points',p_points,'song',g.current_song));
return jsonb_build_object('ok',true);
end;$$;
revoke all on function public.sb_score(uuid,integer) from public;
grant execute on function public.sb_score(uuid,integer) to authenticated;
create or replace function public.sb_public_players(p_game uuid) returns table(id uuid,player_code text,team_id uuid,score integer) language sql stable security definer set search_path='' as $$ select p.id,p.player_code,p.team_id,p.score from public.sb_players p where p.game_id=p_game and not p.excluded $$;
revoke all on function public.sb_public_players(uuid) from public;
grant execute on function public.sb_public_players(uuid) to anon,authenticated;