-- The parts of Supabase the rules rely on.
CREATE ROLE anon; CREATE ROLE authenticated;
CREATE SCHEMA auth; CREATE SCHEMA storage;
CREATE TABLE auth.users (id UUID PRIMARY KEY, email TEXT, raw_user_meta_data JSONB DEFAULT '{}');
CREATE FUNCTION auth.uid() RETURNS UUID LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('test.uid', true), '')::uuid $$;
CREATE FUNCTION auth.role() RETURNS TEXT LANGUAGE sql STABLE AS $$ SELECT current_user::text $$;
CREATE TABLE storage.buckets (id TEXT PRIMARY KEY, name TEXT, public BOOLEAN);
CREATE TABLE storage.objects (id UUID PRIMARY KEY DEFAULT gen_random_uuid(), bucket_id TEXT, name TEXT, UNIQUE (bucket_id, name));
CREATE FUNCTION storage.foldername(name TEXT) RETURNS TEXT[] LANGUAGE sql IMMUTABLE AS $$ SELECT (string_to_array(name,'/'))[1:array_length(string_to_array(name,'/'),1)-1] $$;
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA auth, storage, public TO anon, authenticated;
GRANT ALL ON storage.objects TO anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO anon, authenticated;
INSERT INTO storage.buckets VALUES ('models','models',true),('uas-photos','uas-photos',false),('mission-documents','mission-documents',false);
-- As created in the dashboard of the live project.
CREATE POLICY "Authenticated users can read 13q25d3_0" ON storage.objects FOR SELECT TO authenticated USING (bucket_id = 'uas-photos');
CREATE POLICY "Authenticated users can upload 13q25d3_0" ON storage.objects FOR INSERT TO authenticated WITH CHECK (auth.role() = 'authenticated');
