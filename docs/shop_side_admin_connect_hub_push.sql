-- REFERENCE ONLY (hub branch hub-push-auto, 2026-12-15): NOT applied anywhere.
-- For the shop template (gold-shop-app), as a new migration after v144.
-- «ربط الإشعارات»: the hub calls admin_connect_hub_push as the shop's
-- developer; it creates or updates the three Vault secrets that v143/v144 read
-- (hub_push_url, hub_push_secret, hub_push_shop). The secret is never
-- returned, logged or stored outside the Vault.

create or replace function private.admin_connect_hub_push(p_url text, p_secret text, p_shop text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_name text; v_value text;
begin
  perform private.require_developer();  -- same check as admin_push_tokens (v143)
  if p_url is null or p_url !~ '^https://[a-z0-9.-]+/functions/v1/push$' then
    raise exception 'bad url' using errcode = '22023';
  end if;
  if p_secret is null or length(p_secret) not between 32 and 256 then
    raise exception 'bad secret' using errcode = '22023';
  end if;
  if p_shop is null or p_shop !~ '^[a-z][a-z0-9_]{2,30}$' then
    raise exception 'bad shop' using errcode = '22023';
  end if;
  foreach v_name in array array['hub_push_url', 'hub_push_secret', 'hub_push_shop'] loop
    v_value := case v_name when 'hub_push_url' then p_url
                           when 'hub_push_secret' then p_secret
                           else p_shop end;
    select s.id into v_id from vault.secrets s where s.name = v_name;
    if v_id is null then
      perform vault.create_secret(v_value, v_name, 'hub push (set by the hub)');
    else
      perform vault.update_secret(v_id, v_value);
    end if;
    v_id := null;
  end loop;
  return jsonb_build_object('ok', true);
end $$;

revoke execute on function private.admin_connect_hub_push(text, text, text) from public, anon;
grant execute on function private.admin_connect_hub_push(text, text, text) to authenticated;

create or replace function public.admin_connect_hub_push(p_url text, p_secret text, p_shop text) returns jsonb
language sql security invoker set search_path = '' as $$ select private.admin_connect_hub_push(p_url, p_secret, p_shop); $$;
revoke execute on function public.admin_connect_hub_push(text, text, text) from public, anon;
grant execute on function public.admin_connect_hub_push(text, text, text) to authenticated;
