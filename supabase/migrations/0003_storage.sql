-- Cultivo Control · Migración 0003 · Buckets privados y políticas de Storage
-- Convención de rutas: <workspace_id>/<plant_id|product_id|guide>/<archivo>   (avatars: <user_id>/<archivo>)

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('plant-photos',   'plant-photos',   false, 10485760, array['image/jpeg','image/png','image/webp']),
  ('product-photos', 'product-photos', false, 10485760, array['image/jpeg','image/png','image/webp']),
  ('guides',         'guides',         false, 15728640, array['image/jpeg','image/png','image/webp','application/pdf']),
  ('avatars',        'avatars',        false,  3145728, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

create function storage_ws(obj_name text) returns uuid
language plpgsql immutable as $$
begin return (string_to_array(obj_name, '/'))[1]::uuid;
exception when others then return null; end $$;

create policy ws_files_select on storage.objects for select to authenticated
  using (bucket_id in ('plant-photos','product-photos','guides') and is_member(storage_ws(name)));
create policy ws_files_insert on storage.objects for insert to authenticated
  with check (bucket_id in ('plant-photos','product-photos','guides') and can_edit(storage_ws(name)));
create policy ws_files_update on storage.objects for update to authenticated
  using (bucket_id in ('plant-photos','product-photos','guides') and can_edit(storage_ws(name)));
create policy ws_files_delete on storage.objects for delete to authenticated
  using (bucket_id in ('plant-photos','product-photos','guides') and is_admin(storage_ws(name)));

create policy avatars_own on storage.objects for all to authenticated
  using (bucket_id = 'avatars' and (string_to_array(name, '/'))[1] = auth.uid()::text)
  with check (bucket_id = 'avatars' and (string_to_array(name, '/'))[1] = auth.uid()::text);
