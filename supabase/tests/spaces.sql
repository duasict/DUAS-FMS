-- The personal space, and keeping it apart from the organization.
-- f1 = CRP and f2 = pilot of organization F, e8 has none.
INSERT INTO auth.users(id,email) SELECT uid(w), w||'@test' FROM unnest(ARRAY['f1','f2','e8']) w;
\set F ffffffff-0000-0000-0000-000000000000
INSERT INTO organizations(id,name,owner_id) VALUES (:'F','F',uid('f1'));
UPDATE profiles SET organization_id=:'F', role=CASE id WHEN uid('f1') THEN 'crp' ELSE 'pic' END WHERE id IN (uid('f1'),uid('f2'));

-- Adds an aircraft or mission to a space: 'F', or a person.
CREATE FUNCTION space(place TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT CASE WHEN place='F' THEN quote_literal('ffffffff-0000-0000-0000-000000000000')||',NULL' ELSE 'NULL,'||quote_literal(uid(place)) END $$;
CREATE FUNCTION craft(id TEXT, place TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT format('INSERT INTO aircraft(id,name,type,model,serial_number,organization_id,person_id) VALUES (%L,%L,''vtol'',''m'',''SN1'',%s)', '00000000-0000-0000-0001-0000000000'||id, id, space(place)) $$;
CREATE FUNCTION flight(id TEXT, place TEXT, craft TEXT DEFAULT NULL) RETURNS TEXT LANGUAGE sql AS $$ SELECT format('INSERT INTO missions(id,mission_ref,title,date,time_str,location,aircraft_id,organization_id,person_id) VALUES (%L,''M-1'',''t'',''2026-01-01'',''07:00'',''x'',%L,%s)', '00000000-0000-0000-0002-0000000000'||id, '00000000-0000-0000-0001-0000000000'||craft, space(place)) $$;
CREATE FUNCTION hazard(mission TEXT, place TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT format('INSERT INTO hira_rows(mission_id,hazard,organization_id,person_id) VALUES (%L,''h'',%s)', '00000000-0000-0000-0002-0000000000'||mission, space(place)) $$;

SELECT t('personal: a person without an organization saves an aircraft', run_as('e8', craft('01','e8'))=1);
SELECT t('personal: and a mission with it', run_as('e8', flight('01','e8','01'))=1);
SELECT t('personal: and its hazards', run_as('e8', hazard('01','e8'))=1);
SELECT t('personal: a member has one too', run_as('f2', craft('02','f2'))=1 AND run_as('f2', flight('02','f2','02'))=1);
SELECT t('personal: the CRP cannot see it', run_as('f1', 'SELECT 1 FROM missions')=0 AND run_as('f1','SELECT 1 FROM aircraft')=0);
SELECT t('personal: other people cannot see it', run_as('e8', 'SELECT 1 FROM missions')=1);
SELECT t('personal: nobody adds to someone else''s', run_as('f1', craft('03','f2'))=-1);
SELECT t('personal: nobody changes someone else''s', run_as('f1', $$UPDATE missions SET title='x'$$)=0);
SELECT t('personal: not signed in sees nothing', run_as('anon', 'SELECT 1 FROM missions')=0);

SELECT t('organization: a member adds an aircraft and a mission', run_as('f2', craft('04','F'))=1 AND run_as('f2', flight('04','F','04'))=1);
SELECT t('organization: all members see it', run_as('f1','SELECT 1 FROM missions')=1);
SELECT t('organization: outsiders do not', run_as('e8', $$SELECT 1 FROM missions WHERE organization_id IS NOT NULL$$)=0);
SELECT t('organization: outsiders cannot add to it', run_as('e8', craft('05','F'))=-1);

SELECT t('apart: a personal mission cannot use the organization''s aircraft', run_as('f2', flight('06','f2','04'))=-1);
SELECT t('apart: nor the other way round', run_as('f2', flight('07','F','02'))=-1);
SELECT t('apart: nor by changing it later', run_as('f2', $$UPDATE missions SET aircraft_id='00000000-0000-0000-0001-000000000004' WHERE person_id=auth.uid()$$)=-1);
SELECT t('apart: hazards stay with their mission''s space', run_as('f2', hazard('04','f2'))=-1 AND run_as('f2', hazard('02','F'))=-1);
SELECT t('apart: nobody adds to another person''s mission', run_as('e8', hazard('04','e8'))=-1);
SELECT t('apart: a record cannot be moved out of the organization', run_as('f2', $$UPDATE missions SET organization_id=NULL, person_id=auth.uid() WHERE organization_id IS NOT NULL$$)=-1);
SELECT t('apart: nor into it', run_as('f2', $$UPDATE missions SET person_id=NULL, organization_id=my_org_id() WHERE person_id=auth.uid()$$)=-1);
SELECT run_as('f2', $$INSERT INTO equipment(id,equipment_code,organization_id) VALUES ('00000000-0000-0000-0003-000000000001','E1',my_org_id())$$), run_as('f2', $$INSERT INTO equipment(id,equipment_code,person_id) VALUES ('00000000-0000-0000-0003-000000000002','E2',auth.uid())$$);
SELECT t('apart: also when nothing is linked to it', run_as('f2', $$UPDATE equipment SET organization_id=NULL, person_id=auth.uid() WHERE equipment_code='E1'$$)=-1 AND run_as('f2', $$UPDATE equipment SET person_id=NULL, organization_id=my_org_id() WHERE equipment_code='E2'$$)=-1);
SELECT t('apart: a record needs a space', refused('f2', $$INSERT INTO aircraft(name,type,model) VALUES ('n','vtol','m')$$));
SELECT t('apart: and only one', refused('f2', format($$INSERT INTO aircraft(name,type,model,organization_id,person_id) VALUES ('n','vtol','m',%L,auth.uid())$$, :'F')));
SELECT t('same serial number twice in one personal space is refused', refused('e8', craft('08','e8')));

SELECT t('files: personal photos and documents', run_as('e8', up('uas-photos', uid('e8')||'/1.jpg'))=1 AND run_as('e8', up('mission-documents', uid('e8')||'/M-1/1.pdf'))=1);
SELECT t('files: not in someone else''s space', run_as('f1', up('uas-photos', uid('e8')||'/2.jpg'))=-1 AND run_as('f1', up('mission-documents', uid('e8')||'/2.pdf'))=-1);
SELECT t('files: nor visible to them', run_as('f1', format($$SELECT 1 FROM storage.objects WHERE name LIKE '%s%%'$$, uid('e8')))=0);
SELECT t('files: the dashboard rules are replaced', NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='storage' AND (policyname LIKE '%1ymhm0n%' OR policyname LIKE '%13q25d3%')));

SELECT ask('f2','SELECT leave_organization()');
SELECT t('leaving: the organization''s records are out of reach', run_as('f2','SELECT 1 FROM missions WHERE organization_id IS NOT NULL')=0);
SELECT t('leaving: they stay with the organization', run_as('f1','SELECT 1 FROM missions')=1);
SELECT t('leaving: the personal space is untouched', run_as('f2','SELECT 1 FROM missions')=1 AND run_as('f2','SELECT 1 FROM aircraft')=1);

-- Every table of records knows both spaces. The ones left out belong to organizations,
-- or get their own rules later.
SELECT t('every record can be personal', NOT EXISTS (
  SELECT 1 FROM information_schema.columns o WHERE o.table_schema='public' AND o.column_name='organization_id'
    AND o.table_name NOT IN ('profiles','join_codes','join_requests','membership_history','concurrences','p2p_sessions','alerts')
    AND NOT EXISTS (SELECT 1 FROM information_schema.columns p WHERE p.table_schema='public' AND p.table_name=o.table_name AND p.column_name='person_id')));
SELECT t('every table has access rules', NOT EXISTS (SELECT 1 FROM pg_class WHERE relnamespace='public'::regnamespace AND relkind='r' AND NOT relrowsecurity AND relname<>'results'));
