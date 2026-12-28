\set ON_ERROR_STOP on
\set QUIET on
-- org A: a1 = CRP, a2 = pilot, a3 = outsider without org; org B: b1 = CRP
INSERT INTO auth.users(id,email) VALUES ('00000000-0000-0000-0000-0000000000a1','a1'),('00000000-0000-0000-0000-0000000000a2','a2'),('00000000-0000-0000-0000-0000000000a3','a3'),('00000000-0000-0000-0000-0000000000b1','b1');
INSERT INTO organizations(id,name,code) VALUES ('aaaaaaaa-0000-0000-0000-000000000000','A','AA1'),('bbbbbbbb-0000-0000-0000-000000000000','B','BB1');
INSERT INTO profiles(id) SELECT id FROM auth.users ON CONFLICT DO NOTHING;
UPDATE profiles SET organization_id='aaaaaaaa-0000-0000-0000-000000000000', role=CASE WHEN id::text LIKE '%a1' THEN 'crp' ELSE 'pic' END WHERE id::text ~ 'a[12]$';
UPDATE profiles SET organization_id='bbbbbbbb-0000-0000-0000-000000000000', role='crp' WHERE id::text LIKE '%b1';
INSERT INTO storage.objects(bucket_id,name) VALUES ('uas-photos','bbbbbbbb-0000-0000-0000-000000000000/incidents/secret.jpg');

CREATE TABLE results(n SERIAL, ok BOOLEAN, what TEXT);
-- Runs a statement as a user. Returns its row count, or -1 when refused.
CREATE FUNCTION run_as(who TEXT, stmt TEXT) RETURNS INT LANGUAGE plpgsql AS $$
DECLARE n INT;
BEGIN
  PERFORM set_config('test.uid', CASE WHEN who='anon' THEN '' ELSE '00000000-0000-0000-0000-0000000000'||who END, true);
  EXECUTE 'SET LOCAL ROLE ' || CASE WHEN who='anon' THEN 'anon' ELSE 'authenticated' END;
  BEGIN EXECUTE stmt; GET DIAGNOSTICS n = ROW_COUNT;
  EXCEPTION WHEN insufficient_privilege THEN n := -1; END;
  RESET ROLE; RETURN n;
END $$;
CREATE FUNCTION t(what TEXT, ok BOOLEAN) RETURNS VOID LANGUAGE sql AS $$ INSERT INTO results(ok,what) VALUES (coalesce(ok,false),what) $$;
CREATE FUNCTION up(b TEXT, p TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT format('INSERT INTO storage.objects(bucket_id,name) VALUES (%L,%L)', b, p) $$;
CREATE FUNCTION st(ref TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT crp_concurrence_status FROM missions WHERE mission_ref=ref $$;
CREATE FUNCTION mis(ref TEXT, status TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT format($f$INSERT INTO missions(mission_ref,title,date,time_str,location,crp_concurrence_required,crp_concurrence_status,organization_id) VALUES (%L,'t','2026-01-01','07:00','x',true,%L,'aaaaaaaa-0000-0000-0000-000000000000') ON CONFLICT (mission_ref,organization_id) DO UPDATE SET title='synced', crp_concurrence_status=EXCLUDED.crp_concurrence_status$f$, ref, status) $$;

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

SELECT t('mission: pilot can sync a mission marked approved', run_as('a2', mis('M1','approved'))=1);
SELECT t('mission: that approval is not recorded', st('M1')='');
SELECT t('mission: pilot update syncs', run_as('a2', $$UPDATE missions SET title='edited', crp_concurrence_status='approved' WHERE mission_ref='M1'$$)=1);
SELECT t('mission: the rest of the update is kept', (SELECT title FROM missions WHERE mission_ref='M1')='edited');
SELECT t('mission: approval by update is not recorded', st('M1')='');
SELECT t('mission: another organization''s CRP cannot approve', run_as('b1', $$UPDATE missions SET crp_concurrence_status='approved' WHERE mission_ref='M1'$$)=0);
SELECT t('mission: CRP rejects', run_as('a1', $$UPDATE missions SET crp_concurrence_status='rejected' WHERE mission_ref='M1'$$)=1 AND st('M1')='rejected');
SELECT t('mission: pilot sync does not overturn a rejection', run_as('a2', mis('M1','approved'))=1 AND st('M1')='rejected');
SELECT t('mission: pilot cannot clear a decision', run_as('a2', $$UPDATE missions SET crp_concurrence_status='' WHERE mission_ref='M1'$$)=1 AND st('M1')='rejected');
SELECT t('mission: CRP approves', run_as('a1', $$UPDATE missions SET crp_concurrence_status='approved' WHERE mission_ref='M1'$$)=1 AND st('M1')='approved');
SELECT t('mission: pilot sync keeps the approval', run_as('a2', mis('M1',''))=1 AND st('M1')='approved');
SELECT t('mission: CRP syncs an own approved mission', run_as('a1', mis('M2','approved'))=1 AND st('M2')='approved');
UPDATE missions SET crp_concurrence_status='' WHERE mission_ref='M2';
SELECT t('mission: the database owner is not limited', st('M2')='');

\set C 'INSERT INTO concurrences(mission_id,status,organization_id) SELECT id,\'approved\',organization_id FROM missions WHERE mission_ref=\'M1\''
SELECT t('concurrences: pilot cannot add an approval', run_as('a2', :'C')=-1);
SELECT t('concurrences: CRP can', run_as('a1', :'C')=1);
SELECT t('concurrences: pilot can read it', run_as('a2','SELECT 1 FROM concurrences')=1);
SELECT t('concurrences: pilot cannot change it', run_as('a2',$$UPDATE concurrences SET notes='x'$$)=0);
SELECT t('concurrences: other organization cannot read it', run_as('b1','SELECT 1 FROM concurrences')=0);
\pset format unaligned
\pset tuples_only on
SELECT CASE WHEN ok THEN 'pass  ' ELSE 'FAIL  ' END||what FROM results ORDER BY n;
SELECT count(*) FILTER (WHERE ok)||' passed, '||count(*) FILTER (WHERE NOT ok)||' failed' FROM results;
