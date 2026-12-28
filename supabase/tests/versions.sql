-- Saving, combining, restoring and approving.
-- Organization V: 71 = owner and CRP, 72 and 73 = pilots, 74 = visual observer.
-- 75 = owner of organization W.
INSERT INTO auth.users(id,email) SELECT uid(w), w||'@test' FROM unnest(ARRAY['71','72','73','74','75']) w;
INSERT INTO organizations(id,name,owner_id) VALUES ('77777777-0000-0000-0000-000000000000','V',uid('71')),('88888888-0000-0000-0000-000000000000','W',uid('75'));
UPDATE profiles SET name=left(email,2), organization_id=CASE WHEN id=uid('75') THEN '88888888-0000-0000-0000-000000000000' ELSE '77777777-0000-0000-0000-000000000000' END::uuid,
  role=CASE WHEN id IN (uid('71'),uid('75')) THEN 'crp' WHEN id=uid('74') THEN 'vo' ELSE 'pic' END WHERE id IN (uid('71'),uid('72'),uid('73'),uid('74'),uid('75'));

CREATE FUNCTION rid(n TEXT) RETURNS UUID LANGUAGE sql IMMUTABLE AS $$ SELECT ('00000000-0000-0000-0009-'||lpad(n,12,'0'))::uuid $$;
CREATE FUNCTION space_of(place TEXT) RETURNS UUID LANGUAGE sql AS $$ SELECT CASE place WHEN 'V' THEN '77777777-0000-0000-0000-000000000000'::uuid WHEN 'W' THEN '88888888-0000-0000-0000-000000000000'::uuid ELSE uid(place) END $$;
-- Adds a record, and saves changes that started from a version.
CREATE FUNCTION add(who TEXT, tbl TEXT, n TEXT, place TEXT, fields JSONB) RETURNS TEXT LANGUAGE sql AS $$
  SELECT ask(who, format('SELECT save_record(%L,%L,NULL,%L,%L,%L,%L)', tbl, rid(n), fields, gen_random_uuid(), 'web', space_of(place))) $$;
CREATE FUNCTION save(who TEXT, tbl TEXT, n TEXT, base INT, fields JSONB, aside JSONB DEFAULT '{}', why TEXT DEFAULT '') RETURNS TEXT LANGUAGE sql AS $$
  SELECT ask(who, format('SELECT save_record(%L,%L,%s,%L,%L,%L,reason=>%L,set_aside=>%L)', tbl, rid(n), base, fields, gen_random_uuid(), 'phone', why, aside)) $$;
CREATE FUNCTION answer(reply TEXT, field TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT CASE WHEN reply LIKE 'refused%' THEN reply ELSE reply::jsonb->>field END $$;
CREATE FUNCTION trip(more JSONB DEFAULT '{}') RETURNS JSONB LANGUAGE sql AS $$ SELECT '{"title":"t","date":"2026-01-01","time_str":"07:00","location":"x"}'::jsonb || more $$;
CREATE FUNCTION team(rpic TEXT) RETURNS JSONB LANGUAGE sql AS $$ SELECT jsonb_build_array(jsonb_build_object('role','rpic','name','r','user_id',uid(rpic)), '{"role":"vo","name":"Outside help","user_id":null}'::jsonb) $$;
CREATE FUNCTION hira(likelihood INT, impact INT) RETURNS JSONB LANGUAGE sql AS $$ SELECT jsonb_build_array(jsonb_build_object('hazard','Wind','likelihood',likelihood,'impact',impact,'mitigation','')) $$;
CREATE FUNCTION craft_data(more JSONB DEFAULT '{}') RETURNS JSONB LANGUAGE sql AS $$ SELECT '{"name":"A","type":"vtol","model":"m"}'::jsonb || more $$;
CREATE FUNCTION mi(n TEXT) RETURNS missions LANGUAGE sql AS $$ SELECT m FROM missions m WHERE id=rid(n) $$;
CREATE FUNCTION ac(n TEXT) RETURNS aircraft LANGUAGE sql AS $$ SELECT a FROM aircraft a WHERE id=rid(n) $$;
CREATE FUNCTION versions(n TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT string_agg(coalesce(number::text,'-')||' '||action, ', ' ORDER BY id) FROM record_versions WHERE record_id=rid(n) $$;
CREATE FUNCTION decide_on(n TEXT, version INT, yes BOOLEAN) RETURNS TEXT LANGUAGE sql AS $$ SELECT format('SELECT decide_mission(%L,%s,%L,%L)->>''status''', rid(n), version, yes, 'note') $$;

-- ── Adding ──
SELECT t('add: a mission gets version 1', answer(add('72','missions','1','V',trip()),'version')='1' AND versions('1')='1 created');
SELECT t('number: the cloud hands it out', (mi('1')).mission_ref ~ ('^UAS-'||extract(year FROM now() AT TIME ZONE 'Asia/Manila')||'-001$'));
SELECT add('73','missions','2','V',trip()), add('72','missions','3','72',trip()), add('75','missions','4','W',trip());
SELECT t('number: counts on within the organization', right((mi('2')).mission_ref,3)='002');
SELECT t('number: separate for a personal space and another organization', right((mi('3')).mission_ref,3)='001' AND right((mi('4')).mission_ref,3)='001');
SELECT t('number: the prefix is a setting of the CRP', run_as('71',$$UPDATE organizations SET mission_prefix='DVO', primary_color='#112233'$$)=1 AND run_as('72',$$UPDATE organizations SET mission_prefix='X'$$)=0);
SELECT add('72','missions','5','V',trip());
SELECT t('number: a new prefix counts on', (mi('5')).mission_ref LIKE 'DVO-%-003');
SELECT t('number: cannot be chosen', add('72','missions','6','V',trip('{"mission_ref":"UAS-1"}')) LIKE 'refused%');
SELECT t('add: not in another organization', add('72','missions','6','W',trip()) LIKE 'refused%');
SELECT t('add: not in someone else''s space', add('72','missions','6','73',trip()) LIKE 'refused%');
SELECT t('add: not signed in is refused', add('anon','missions','6','V',trip()) LIKE 'refused%');
SELECT t('add: not over an existing record', add('75','missions','1','W',trip()) LIKE 'refused%' AND (mi('1')).organization_id=space_of('V'));
SELECT t('add: only records of the list', ask('71', format('SELECT save_record(%L,%L,NULL,%L,%L,%L,%L)','profiles',rid('6'),'{}',gen_random_uuid(),'web',space_of('V'))) LIKE 'refused%');
SELECT t('add: says who and on what', EXISTS (SELECT 1 FROM record_versions WHERE record_id=rid('1') AND saved_by=uid('72') AND saved_by_name='72' AND device='web'));
SELECT t('direct: nobody writes past the history', run_as('71',$$UPDATE missions SET title='x'$$)=-1 AND run_as('71',$$DELETE FROM missions$$)=-1 AND run_as('71',$$UPDATE aircraft SET name='x'$$)=-1 AND run_as('71',$$UPDATE equipment SET name='x'$$)=-1 AND run_as('71',$$DELETE FROM battery_logs$$)=-1);
SELECT t('direct: the history cannot be changed', run_as('71',$$UPDATE record_versions SET data='{}'$$)=-1 AND run_as('71','DELETE FROM record_versions')=-1);
SELECT t('history: members read it, others do not', run_as('74',format('SELECT 1 FROM record_versions WHERE record_id=%L',rid('1')))=1 AND run_as('75',format('SELECT 1 FROM record_versions WHERE record_id=%L',rid('1')))=0);
SELECT t('history: a personal one is private', run_as('71',format('SELECT 1 FROM record_versions WHERE record_id=%L',rid('3')))=0 AND run_as('72',format('SELECT 1 FROM record_versions WHERE record_id=%L',rid('3')))=1);

-- ── Saving ──
SELECT t('save: makes the next version', answer(save('73','missions','1',1,'{"title":"two"}'),'version')='2' AND (mi('1')).title='two' AND (mi('1')).version=2);
SELECT t('save: keeps what changed, and the earlier value', (SELECT changed FROM record_versions WHERE record_id=rid('1') AND number=2)=ARRAY['title'] AND (SELECT data->>'title' FROM record_versions WHERE record_id=rid('1') AND number=1)='t');
SELECT t('save: without a change makes none', answer(save('73','missions','1',2,'{"title":"two"}'),'version')='2');
SELECT t('save: another organization cannot', save('75','missions','1',2,'{"title":"x"}') LIKE 'refused%');
SELECT t('save: the CRP cannot reach a personal one', save('71','missions','3',1,'{"title":"x"}') LIKE 'refused%');
SELECT t('save: an unknown field is refused', save('72','missions','1',2,'{"approval":"approved"}') LIKE 'refused%' AND save('72','missions','1',2,'{"version":9}') LIKE 'refused%');
SELECT t('save: a version that does not exist is refused', save('72','missions','1',9,'{"title":"x"}') LIKE 'refused%');
-- The same save sent twice, as after a lost connection.
CREATE TEMP TABLE twice AS SELECT format('SELECT save_record(%L,%L,2,%L,%L,%L)','missions',rid('1'),'{"objective":"o"}',gen_random_uuid(),'phone') AS call;
SELECT t('save: sent twice counts once', (SELECT ask('72',call) FROM twice)::jsonb=(SELECT ask('72',call) FROM twice)::jsonb AND now_true($$(SELECT max(number) FROM record_versions WHERE record_id=rid('1'))=3$$));

-- ── Two people ──
SELECT t('combine: different fields are both kept', answer(save('73','missions','1',2,'{"environment":"e"}'),'combined')='true' AND (mi('1')).objective='o' AND (mi('1')).environment='e');
SELECT t('combine: the other person is told', run_as('72','SELECT 1 FROM alerts')=1 AND run_as('73','SELECT 1 FROM alerts')=0);
SELECT t('combine: a whole record with one change is fine too', answer(save('72','missions','1',1,trip('{"weather_forecast":"dry"}')),'status')='saved' AND (mi('1')).title='two' AND (mi('1')).weather_forecast='dry');
SELECT t('clash: the same field is not saved', answer(save('73','missions','1',1,'{"title":"three","notams":"n"}'),'status')='conflict' AND (mi('1')).title='two' AND (mi('1')).notams IS NULL);
SELECT t('clash: shows all three values', (save('73','missions','1',1,'{"title":"three"}')::jsonb->'fields')='{"title":{"base":"t","mine":"three","theirs":"two"}}');
SELECT t('clash: the same new value is none', answer(save('73','missions','1',1,'{"title":"two"}'),'status')='saved');
SELECT t('clash: a pin and its place name belong together', answer(save('72','missions','1',5,'{"location":"Davao","latitude":7,"longitude":125}'),'version')='6' AND answer(save('73','missions','1',5,'{"latitude":14.5}'),'status')='conflict');
SELECT add('72','missions','7','V',trip()), save('72','missions','7',1,'{"latitude":7}');
SELECT t('clash: also when one moved the pin and the other renamed the place', answer(save('73','missions','7',1,'{"location":"Tagum"}'),'status')='conflict');
SELECT t('clash: the value not picked stays in the history', answer(save('73','missions','1',6,'{"notams":"n"}','{"title":"three"}'),'version')='7' AND now_true($$EXISTS (SELECT 1 FROM record_versions WHERE record_id=rid('1') AND number IS NULL AND action='set_aside' AND data='{"title":"three"}')$$));
SELECT t('documents: two added at the same time are both kept', answer(save('72','missions','1',7,'{"documents":{"d1":{"type":"travel_order","permission_type":"","path":"p1","notes":""}}}'),'status')='saved' AND answer(save('73','missions','1',7,'{"documents":{"d2":{"type":"site_permission","permission_type":"LGU","path":"p2","notes":""}}}'),'combined')='true' AND (SELECT count(*) FROM jsonb_object_keys((mi('1')).documents))=2);
SELECT t('documents: one is removed, the other stays', answer(save('72','missions','1',9,'{"documents":{"d1":null}}'),'version')='10' AND (SELECT string_agg(k,',') FROM jsonb_object_keys((mi('1')).documents) k)='d2');
SELECT t('crew: one RPIC at most', save('72','missions','1',10,jsonb_build_object('crew',team('72')||team('73'))) LIKE 'refused%');
SELECT t('crew: the RPIC is a pilot of the organization', save('72','missions','1',10,jsonb_build_object('crew',team('75'))) LIKE 'refused%' AND save('72','missions','1',10,jsonb_build_object('crew',team('74'))) LIKE 'refused%' AND save('72','missions','1',10,'{"crew":[{"role":"rpic","name":"x","user_id":null}]}') LIKE 'refused%');
SELECT t('crew: saved', answer(save('72','missions','1',10,jsonb_build_object('crew',team('72'))),'version')='11');
SELECT t('cancel: is a version too', answer(save('72','missions','2',1,'{"cancelled":true}'),'version')='2' AND (mi('2')).status='cancelled');

-- ── Risk and approval ──
SELECT t('risk: comes from the HIRA', answer(save('72','missions','1',11,jsonb_build_object('hira',hira(3,4))),'version')='12' AND (mi('1')).risk=12);
SELECT t('risk: a wrong HIRA is refused', save('72','missions','1',12,jsonb_build_object('hira',hira(6,1))) LIKE 'refused%');
SELECT t('approve: a pilot cannot', ask('72',decide_on('1',12,true)) LIKE 'refused%');
SELECT t('approve: another organization''s CRP cannot', ask('75',decide_on('1',12,true)) LIKE 'refused%');
SELECT t('approve: only the version seen', ask('71',decide_on('1',11,true))='changed' AND (mi('1')).approval='');
SELECT t('approve: by the CRP', ask('71',decide_on('1',12,true))='decided' AND (mi('1')).approval='approved');
SELECT t('approve: a decision is kept', run_as('72',format('SELECT 1 FROM mission_approvals WHERE mission_id=%L',rid('1')))=1 AND run_as('71','DELETE FROM mission_approvals')=-1 AND run_as('75','SELECT 1 FROM mission_approvals')=0);
SELECT t('approve: another edit keeps it', answer(save('72','missions','1',12,'{"objective":"p"}'),'version')='13' AND (mi('1')).approval='approved');
SELECT t('approve: a changed HIRA clears it', answer(save('72','missions','1',13,jsonb_build_object('hira',hira(5,5))),'version')='14' AND (mi('1')).approval='');
SELECT ask('71',decide_on('1',14,true));
SELECT t('approve: a combined version clears it', answer(save('72','missions','1',14,'{"objective":"q"}'),'version')='15' AND (mi('1')).approval='approved' AND answer(save('73','missions','1',14,'{"notams":"m"}'),'version')='16' AND (mi('1')).approval='');
SELECT t('approve: both changing the HIRA is a clash', answer(save('72','missions','1',16,jsonb_build_object('hira',hira(2,5))),'version')='17' AND save('73','missions','1',16,jsonb_build_object('hira',hira(1,1)))::jsonb->'fields' ? 'hira');
SELECT t('approve: a reject shows', ask('71',decide_on('1',17,false))='decided' AND (mi('1')).approval='rejected');
SELECT t('approve: low risk needs none', ask('71',decide_on('5',1,true)) LIKE 'refused%');
SELECT t('approve: a personal mission has no CRP', answer(save('72','missions','3',1,jsonb_build_object('hira',hira(5,5))),'version')='2' AND ask('72',decide_on('3',2,true)) LIKE 'refused%');
SELECT t('advice: only from a CRP', save('72','missions','1',17,'{"advisory_notes":"a"}') LIKE 'refused%' AND answer(save('71','missions','1',17,'{"advisory_notes":"a"}'),'version')='18');

-- ── Restoring ──
CREATE FUNCTION bring_back(who TEXT, tbl TEXT, n TEXT, number INT, base INT) RETURNS TEXT LANGUAGE sql AS $$ SELECT ask(who, format('SELECT restore_version(%L,%L,%s,%s,%L,%L)', tbl, rid(n), number, base, gen_random_uuid(), 'web')) $$;
SELECT t('restore: only from the latest version', answer(bring_back('73','missions','1',1,17),'status')='changed' AND (mi('1')).version=18);
SELECT t('restore: makes a new version', answer(bring_back('73','missions','1',12,18),'version')='19' AND (mi('1')).objective='o' AND (mi('1')).risk=12 AND (mi('1')).approval='');
SELECT t('restore: nothing in between is lost', (SELECT count(*) FROM record_versions WHERE record_id=rid('1') AND number IS NOT NULL)=19 AND (SELECT restored_from FROM record_versions WHERE record_id=rid('1') AND number=19)=12);
SELECT t('restore: a pilot does not remove the CRP''s advice', (mi('1')).advisory_notes='a');
SELECT t('restore: documents come and go with it', answer(bring_back('73','missions','1',9,19),'version')='20' AND (SELECT count(*) FROM jsonb_object_keys((mi('1')).documents))=2 AND answer(bring_back('73','missions','1',7,20),'version')='21' AND (mi('1')).documents='{}');
SELECT t('restore: another organization cannot', bring_back('75','missions','1',1,21) LIKE 'refused%');

-- ── Aircraft and equipment ──
SELECT t('fleet: without a serial number or code is fine, also twice', answer(add('74','aircraft','11','V',craft_data()),'version')='1' AND answer(add('72','aircraft','12','V',craft_data()),'version')='1' AND answer(add('72','equipment','13','V','{"name":"b"}'),'version')='1' AND answer(add('72','equipment','14','V','{"name":"c"}'),'version')='1');
SELECT t('fleet: grounding', answer(save('72','aircraft','11',1,'{"status":"unserviceable"}'),'version')='2');
SELECT t('grounding wins over a return that had not seen it', answer(save('73','aircraft','11',1,'{"status":"serviceable","name":"B"}'),'status')='saved' AND (ac('11')).status='unserviceable' AND (ac('11')).name='B');
SELECT t('grounding: any member returns it to service', answer(save('74','aircraft','11',3,'{"status":"serviceable"}'),'version')='4' AND (ac('11')).status='serviceable');
SELECT save('72','aircraft','11',4,'{"status":"under_maintenance"}');
SELECT t('grounding wins although the return started from an earlier grounding', answer(save('73','aircraft','11',2,'{"status":"serviceable"}'),'kept_grounded')='true' AND (ac('11')).status='under_maintenance');
SELECT t('grounding: the more serious one stays', answer(save('73','aircraft','11',4,'{"status":"unserviceable"}'),'version')='6' AND (ac('11')).status='unserviceable' AND answer(save('72','aircraft','11',4,'{"status":"under_maintenance"}'),'kept_grounded')='true' AND (ac('11')).status='unserviceable');
SELECT save('74','aircraft','11',6,'{"status":"serviceable"}'), save('72','aircraft','11',7,'{"name":"C"}');
CREATE TEMP TABLE both_changed AS SELECT save('73','aircraft','11',7,'{"status":"unserviceable","name":"D"}') AS reply;
SELECT t('grounding does not wait for a choice about another field', (SELECT answer(reply,'status') FROM both_changed)='conflict' AND (ac('11')).status='unserviceable' AND (ac('11')).name='C' AND (ac('11')).version=9);
SELECT t('grounding: sending it again changes nothing', answer(save('73','aircraft','11',7,'{"status":"unserviceable","name":"D"}'),'status')='conflict' AND (ac('11')).version=9);
SELECT t('grounding: restoring does not return it to service', answer(bring_back('72','aircraft','11',1,9),'version')='10' AND (ac('11')).name='A' AND (ac('11')).status='unserviceable');
SELECT t('grounding: works for equipment', answer(save('72','equipment','13',1,'{"condition":"unserviceable"}'),'version')='2' AND answer(save('73','equipment','13',1,'{"condition":"serviceable","notes":"n"}'),'version')='3' AND now_true($$(SELECT condition FROM equipment WHERE id=rid('13'))='unserviceable'$$));
SELECT t('archive: instead of deleting, and back', answer(save('72','aircraft','12',1,'{"archived":true}'),'version')='2' AND (ac('12')).archived AND answer(save('72','aircraft','12',2,'{"archived":false}'),'version')='3');
SELECT t('apart: a mission cannot use a personal aircraft', answer(add('72','aircraft','15','72',craft_data()),'version')='1' AND save('72','missions','5',1,jsonb_build_object('aircraft_id',rid('15'))) LIKE 'refused%');

-- ── Logs ──
CREATE FUNCTION bat(more JSONB DEFAULT '{}') RETURNS JSONB LANGUAGE sql AS $$ SELECT '{"battery_id":"B1","log_date":"2026-01-01","charge_cycles":5}'::jsonb || more $$;
CREATE FUNCTION void(who TEXT, tbl TEXT, n TEXT, why TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT ask(who, format('SELECT void_log(%L,%L,%L,%L,%L)', tbl, rid(n), why, gen_random_uuid(), 'web')) $$;
SELECT t('logs: any member adds each kind', answer(add('74','battery_logs','21','V',bat()),'version')='1' AND answer(add('72','maintenance_logs','22','V','{"maintenance_date":"2026-01-01","maintenance_type":"scheduled"}'),'version')='1' AND answer(add('72','incident_reports','23','V','{"incident_date":"2026-01-01","severity":"minor"}'),'version')='1');
SELECT t('logs: a correction needs a reason', save('74','battery_logs','21',1,'{"charge_cycles":6}') LIKE 'refused%');
SELECT t('logs: the author corrects', answer(save('74','battery_logs','21',1,'{"charge_cycles":6}','{}','typo'),'version')='2' AND now_true($$EXISTS (SELECT 1 FROM record_versions WHERE record_id=rid('21') AND number=2 AND reason='typo' AND action='corrected')$$));
SELECT t('logs: the original stays', (SELECT data->>'charge_cycles' FROM record_versions WHERE record_id=rid('21') AND number=1)='5');
SELECT t('logs: another member cannot, the CRP can', save('72','battery_logs','21',2,'{"charge_cycles":7}','{}','x') LIKE 'refused%' AND answer(save('71','battery_logs','21',2,'{"charge_cycles":7}','{}','x'),'version')='3');
SELECT t('logs: voiding needs a reason', void('74','battery_logs','21',' ') LIKE 'refused%');
SELECT t('logs: another member cannot void', void('72','battery_logs','21','x') LIKE 'refused%');
SELECT t('logs: voided stays visible', answer(void('74','battery_logs','21','wrong battery'),'status')='voided' AND run_as('72',$$SELECT 1 FROM battery_logs WHERE voided_at IS NOT NULL AND void_reason='wrong battery'$$)=1 AND versions('21') LIKE '%4 voided');
SELECT t('logs: a voided one is final', save('74','battery_logs','21',4,'{"charge_cycles":8}','{}','x') LIKE 'refused%' AND void('74','battery_logs','21','again') LIKE 'refused%');
SELECT t('logs: only logs are voided', void('71','aircraft','11','x') LIKE 'refused%' AND bring_back('71','battery_logs','21',1,4) LIKE 'refused%');
SELECT t('logs: a reporter from elsewhere is refused', add('72','incident_reports','24','V',jsonb_build_object('incident_date','2026-01-01','reporter_id',uid('75'))) LIKE 'refused%');

-- ── Alerts ──
SELECT t('alerts: everyone keeps their own', run_as('74',$$INSERT INTO alerts(type,title,message,user_id) VALUES ('weather','w','m',auth.uid())$$)=1 AND run_as('74',$$UPDATE alerts SET is_read=true$$)=1 AND run_as('71','SELECT 1 FROM alerts WHERE type=''weather''')=0);
SELECT t('alerts: not for someone else', run_as('74',format($$INSERT INTO alerts(type,title,message,user_id) VALUES ('weather','w','m',%L)$$,uid('71')))=-1);
SELECT t('functions: helpers are not open to the apps', NOT EXISTS (SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND proname IN ('log_version','write_fields','lock_record','next_mission_ref','finish_save','earlier_answer','tell','begin_flight','check_people') AND has_function_privilege('authenticated',oid,'EXECUTE')));
