-- 「保存して公開」したら、すぐに公開サイトの作り直しをGitHubに依頼する
-- 事前に：Vault に github_dispatch_token という名前でトークンを登録しておく（手順は別途）
create extension if not exists pg_net with schema extensions;

create or replace function public._notify_site_build()
returns trigger
language plpgsql
security definer
set search_path = public, extensions
as $$
declare tok text;
begin
  select decrypted_secret into tok from vault.decrypted_secrets where name = 'github_dispatch_token' limit 1;
  if tok is null then
    return null;  -- トークン未登録なら何もしない（保存自体は止めない）
  end if;
  perform net.http_post(
    url     := 'https://api.github.com/repos/sena-sorq1023/dropzone-site-test/dispatches',
    headers := jsonb_build_object(
                 'Authorization', 'Bearer ' || tok,
                 'Accept', 'application/vnd.github+json',
                 'User-Agent', 'dropzone-supabase',
                 'Content-Type', 'application/json'),
    body    := jsonb_build_object('event_type', 'publish')
  );
  return null;
end $$;

revoke all on function public._notify_site_build() from public, anon, authenticated;

do $$
declare t text;
begin
  foreach t in array array['teams','players','tournaments','tournament_stages','standings','player_stats','transfers','articles','staff']
  loop
    if to_regclass('public.' || t) is not null then
      execute format('drop trigger if exists site_build on public.%I', t);
      execute format('create trigger site_build after insert or update or delete on public.%I for each statement execute function public._notify_site_build()', t);
    end if;
  end loop;
end $$;
