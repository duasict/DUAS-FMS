-- Files.
-- org A: a1 = CRP, a2 = pilot, a3 = outsider without org; org B: b1 = CRP
INSERT INTO auth.users(id,email) VALUES ('00000000-0000-0000-0000-0000000000a1','a1'),('00000000-0000-0000-0000-0000000000a2','a2'),('00000000-0000-0000-0000-0000000000a3','a3'),('00000000-0000-0000-0000-0000000000b1','b1');
INSERT INTO organizations(id,name,owner_id) VALUES ('aaaaaaaa-0000-0000-0000-000000000000','A','00000000-0000-0000-0000-0000000000a1'),('bbbbbbbb-0000-0000-0000-000000000000','B','00000000-0000-0000-0000-0000000000b1');
UPDATE profiles SET organization_id='aaaaaaaa-0000-0000-0000-000000000000', role=CASE WHEN id::text LIKE '%a1' THEN 'crp' ELSE 'pic' END WHERE id::text ~ 'a[12]$';
UPDATE profiles SET organization_id='bbbbbbbb-0000-0000-0000-000000000000', role='crp' WHERE id::text LIKE '%b1';
INSERT INTO storage.objects(bucket_id,name) VALUES ('uas-photos','bbbbbbbb-0000-0000-0000-000000000000/incidents/secret.jpg');

CREATE FUNCTION up(b TEXT, p TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT format('INSERT INTO storage.objects(bucket_id,name) VALUES (%L,%L)', b, p) $$;
\set A aaaaaaaa-0000-0000-0000-000000000000
\set B bbbbbbbb-0000-0000-0000-000000000000
SELECT t('photo: member uploads to own organization', run_as('a2', up('uas-photos', :'A'||'/incidents/1.jpg'))=1);
SELECT t('photo: member reads own organization', run_as('a2', $$SELECT 1 FROM storage.objects WHERE name LIKE 'aaaaaaaa%'$$)=1);
SELECT t('photo: member cannot upload to another organization', run_as('a2', up('uas-photos', :'B'||'/incidents/2.jpg'))=-1);
SELECT t('photo: member cannot read another organization', run_as('a2', $$SELECT 1 FROM storage.objects WHERE name LIKE 'bbbbbbbb%'$$)=0);
SELECT t('photo: a path without an organization is refused', run_as('a2', up('uas-photos','incidents/3.jpg'))=-1);
SELECT t('photo: a file outside any folder is refused', run_as('a2', up('uas-photos','3.jpg'))=-1);
SELECT t('photo: user without organization is refused', run_as('a3', up('uas-photos', :'A'||'/x/4.jpg'))=-1);
SELECT t('photo: not signed in is refused', run_as('anon', up('uas-photos', :'A'||'/x/5.jpg'))=-1);
SELECT t('models: nobody uploads from the app', run_as('a1', up('models','MobileFaceNet.tflite'))=-1);
SELECT t('documents: upload to own organization still works', run_as('a2', up('mission-documents', :'A'||'/UAS-1/a.pdf'))=1);
SELECT t('documents: replacing own file still works', run_as('a2', up('mission-documents', :'A'||'/UAS-1/a.pdf')||' ON CONFLICT (bucket_id,name) DO UPDATE SET name=EXCLUDED.name')=1);
SELECT t('documents: upload to another organization is refused', run_as('a2', up('mission-documents', :'B'||'/UAS-1/a.pdf'))=-1);
