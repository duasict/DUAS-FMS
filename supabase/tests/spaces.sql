-- The personal space, and keeping it apart from the organization.
-- f1 = CRP and f2 = pilot of organization F, e8 has none.
INSERT INTO auth.users(id,email) SELECT uid(w), w||'@test' FROM unnest(ARRAY['f1','f2','e8']) w;
\set F ffffffff-0000-0000-0000-000000000000
INSERT INTO organizations(id,name,owner_id) VALUES (:'F','F',uid('f1'));
UPDATE profiles SET organization_id=:'F', role=CASE id WHEN uid('f1') THEN 'crp' ELSE 'pic' END WHERE id IN (uid('f1'),uid('f2'));

-- Adds a record to a space: 'F', or a person.
CREATE FUNCTION put(who TEXT, tbl TEXT, id TEXT, place TEXT, fields TEXT) RETURNS BOOLEAN LANGUAGE sql AS $$ SELECT NOT refused(who, format('SELECT save_record(%L,%L,NULL,%L,%L,%L,%L)', tbl, '00000000-0000-0000-0001-0000000000'||id, fields, gen_random_uuid(), 'web', CASE WHEN place='F' THEN 'ffffffff-0000-0000-0000-000000000000' ELSE uid(place) END)) $$;
CREATE FUNCTION craft(who TEXT, id TEXT, place TEXT) RETURNS BOOLEAN LANGUAGE sql AS $$ SELECT put(who,'aircraft',id,place,'{"name":"n","type":"vtol","model":"m","serial_number":"SN1"}') $$;
CREATE FUNCTION flight(who TEXT, id TEXT, place TEXT, craft TEXT) RETURNS BOOLEAN LANGUAGE sql AS $$ SELECT put(who,'missions',id,place,'{"title":"t","date":"2026-01-01","time_str":"07:00","location":"x","aircraft_id":"00000000-0000-0000-0001-0000000000'||craft||'"}') $$;
CREATE FUNCTION rename(who TEXT, id TEXT) RETURNS BOOLEAN LANGUAGE sql AS $$ SELECT NOT refused(who, format('SELECT save_record(''missions'',%L,1,''{"title":"x"}'',%L,''web'')', '00000000-0000-0000-0001-0000000000'||id, gen_random_uuid())) $$;

SELECT t('personal: a person without an organization saves an aircraft', craft('e8','01','e8'));
SELECT t('personal: and a mission with it', flight('e8','11','e8','01'));
SELECT t('personal: a member has one too', craft('f2','02','f2') AND flight('f2','12','f2','02'));
SELECT t('personal: the CRP cannot see it', run_as('f1','SELECT 1 FROM missions')=0 AND run_as('f1','SELECT 1 FROM aircraft')=0);
SELECT t('personal: other people cannot see it', run_as('e8','SELECT 1 FROM missions')=1);
SELECT t('personal: nobody adds to someone else''s', NOT craft('f1','03','f2'));
SELECT t('personal: nobody changes someone else''s', NOT rename('f1','12') AND rename('f2','12'));
SELECT t('personal: not signed in sees nothing', run_as('anon','SELECT 1 FROM missions')<=0);

SELECT t('organization: a member adds an aircraft and a mission', craft('f2','04','F') AND flight('f2','14','F','04'));
SELECT t('organization: all members see it', run_as('f1','SELECT 1 FROM missions')=1);
SELECT t('organization: outsiders do not', run_as('e8',$$SELECT 1 FROM missions WHERE organization_id IS NOT NULL$$)=0);
SELECT t('organization: outsiders cannot add to it', NOT craft('e8','05','F'));

SELECT t('apart: a personal mission cannot use the organization''s aircraft', NOT flight('f2','16','f2','04'));
SELECT t('apart: nor the other way round', NOT flight('f2','17','F','02'));
SELECT t('apart: nor by changing it later', refused('f2', format('SELECT save_record(''missions'',%L,2,%L,%L,''web'')','00000000-0000-0000-0001-000000000012','{"aircraft_id":"00000000-0000-0000-0001-000000000004"}',gen_random_uuid())));
SELECT t('apart: a record cannot move, not even in the dashboard', refused_here($$UPDATE missions SET organization_id=NULL, person_id=uid('f2') WHERE organization_id IS NOT NULL$$));
SELECT t('apart: a record needs exactly one space', refused_here($$INSERT INTO aircraft(name,type,model) VALUES ('n','vtol','m')$$) AND refused_here($$INSERT INTO aircraft(name,type,model,organization_id,person_id) VALUES ('n','vtol','m','ffffffff-0000-0000-0000-000000000000',uid('f2'))$$));
SELECT t('same serial number twice in one personal space is refused', NOT craft('e8','08','e8'));

SELECT t('files: personal photos and documents', run_as('e8', up('uas-photos', uid('e8')||'/1.jpg'))=1 AND run_as('e8', up('mission-documents', uid('e8')||'/M-1/1.pdf'))=1);
SELECT t('files: not in someone else''s space', run_as('f1', up('uas-photos', uid('e8')||'/2.jpg'))=-1 AND run_as('f1', up('mission-documents', uid('e8')||'/2.pdf'))=-1);
SELECT t('files: nor visible to them', run_as('f1', format($$SELECT 1 FROM storage.objects WHERE name LIKE '%s%%'$$, uid('e8')))=0);
SELECT t('files: the dashboard rules are replaced', NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND (policyname LIKE '%1ymhm0n%' OR policyname LIKE '%13q25d3%')));

SELECT ask('f2','SELECT leave_organization()');
SELECT t('leaving: the organization''s records are out of reach', run_as('f2','SELECT 1 FROM missions WHERE organization_id IS NOT NULL')=0);
SELECT t('leaving: they stay with the organization', run_as('f1','SELECT 1 FROM missions')=1);
SELECT t('leaving: the personal space is untouched', run_as('f2','SELECT 1 FROM missions')=1 AND run_as('f2','SELECT 1 FROM aircraft')=1 AND rename('f2','12'));

-- Every table of records knows both spaces. The ones left out belong to organizations,
-- or get their own rules later.
SELECT t('every record can be personal', NOT EXISTS (
  SELECT 1 FROM information_schema.columns o WHERE o.table_schema='public' AND o.column_name='organization_id'
    AND o.table_name NOT IN ('profiles','join_codes','join_requests','membership_history','mission_approvals','alerts')
    AND NOT EXISTS (SELECT 1 FROM information_schema.columns p WHERE p.table_schema='public' AND p.table_name=o.table_name AND p.column_name='person_id')));
SELECT t('every table has access rules', NOT EXISTS (SELECT 1 FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r' AND NOT relrowsecurity AND relname<>'results'));
