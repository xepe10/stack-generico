-- erp_20: quita EXECUTE a PUBLIC/anon/authenticated sobre public.rls_auto_enable()
-- (función de event trigger 'ensure_rls' que trae el proyecto Supabase; SECURITY DEFINER).
-- Los event triggers no verifican el permiso EXECUTE del usuario que ejecuta el DDL, así que sigue funcionando.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
              WHERE n.nspname = 'public' AND p.proname = 'rls_auto_enable' AND p.pronargs = 0) THEN
    REVOKE EXECUTE ON FUNCTION public.rls_auto_enable() FROM PUBLIC;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
      REVOKE EXECUTE ON FUNCTION public.rls_auto_enable() FROM anon;
    END IF;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
      REVOKE EXECUTE ON FUNCTION public.rls_auto_enable() FROM authenticated;
    END IF;
  END IF;
END $$;
