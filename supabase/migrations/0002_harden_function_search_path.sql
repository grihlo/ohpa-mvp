-- Harden SECURITY DEFINER functions: pin an empty search_path so they can't be
-- hijacked via a caller-controlled search_path. All references inside are already
-- schema-qualified (public.* / auth.uid()); built-ins resolve via implicit pg_catalog.
alter function public.is_member(uuid) set search_path = '';
alter function public.create_relationship() set search_path = '';
alter function public.join_relationship(text) set search_path = '';
