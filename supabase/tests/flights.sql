-- Flying, and entering a flight later. Uses the people of versions.sql.
CREATE FUNCTION go(who TEXT, n TEXT, base INT, fields JSONB DEFAULT '{}', offline JSONB DEFAULT NULL) RETURNS TEXT LANGUAGE sql AS $$
  SELECT ask(who, format('SELECT start_flight(%L,%s,%L,now(),%L,%L,%L)', rid(n), base, fields, gen_random_uuid(), 'phone', offline)) $$;
CREATE FUNCTION done(who TEXT, n TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT ask(who, format('SELECT complete_flight(%L,now(),%L)', rid(n), 'phone')) $$;
CREATE FUNCTION later(who TEXT, n TEXT, base INT) RETURNS TEXT LANGUAGE sql AS $$ SELECT ask(who, format('SELECT enter_flight_later(%L,%s,now(),%L)', rid(n), base, gen_random_uuid())) $$;
CREATE FUNCTION tick(n TEXT, i INT DEFAULT 0, place TEXT DEFAULT 'V') RETURNS TEXT LANGUAGE sql AS $$ SELECT format('INSERT INTO checklist_items(mission_id,checklist_type,section,item_index,item_text,status,organization_id,person_id) VALUES (%L,''preflight'',''A'',%s,''i'',1,%s)', rid(n), i, CASE WHEN place='V' THEN quote_literal(space_of('V'))||',NULL' ELSE 'NULL,'||quote_literal(uid(place)) END) $$;
CREATE FUNCTION write_log(n TEXT, place TEXT DEFAULT 'V') RETURNS TEXT LANGUAGE sql AS $$ SELECT format('INSERT INTO flight_logs(id,mission_id,rpic,version,organization_id,person_id) VALUES (%L,%L,''r'',5,%s)', rid('9'||n), rid(n), CASE WHEN place='V' THEN quote_literal(space_of('V'))||',NULL' ELSE 'NULL,'||quote_literal(uid(place)) END) $$;
CREATE FUNCTION plan(n TEXT, rpic TEXT, more JSONB DEFAULT '{}') RETURNS TEXT LANGUAGE sql AS $$ SELECT add(rpic,'missions',n,'V',trip(jsonb_build_object('crew',team(rpic))||more)) $$;

-- ── A normal flight ──
SELECT plan('31','72');
SELECT t('records: the RPIC fills in the checklist before the flight', run_as('72',tick('31'))=1);
SELECT t('records: nobody else, also not the CRP', run_as('73',tick('31',1))=-1 AND run_as('71',tick('31',2))=-1 AND run_as('75',tick('31',3))=-1);
SELECT t('records: other members see them', run_as('73',format('SELECT 1 FROM checklist_items WHERE mission_id=%L',rid('31')))=1);
SELECT t('records: checklist times', run_as('72',format('INSERT INTO checklist_times(mission_id,checklist_type,started_at,organization_id) VALUES (%L,''preflight'',now(),%L)',rid('31'),space_of('V')))=1);
SELECT t('start: only the RPIC', go('73','31',1) LIKE 'refused%' AND go('71','31',1) LIKE 'refused%');
SELECT t('start: locks the plan', answer(go('72','31',1),'status')='started' AND (mi('31')).status='in_progress' AND (mi('31')).flown_version=1);
SELECT t('start: a second time does nothing', answer(go('72','31',1),'status')='already_started');
SELECT t('locked: a late change is kept in the history only', answer(save('73','missions','31',1,'{"title":"late"}'),'status')='locked' AND (mi('31')).title='t' AND versions('31')='1 created, - set_aside');
SELECT t('locked: cannot be restored, cancelled or decided on', bring_back('72','missions','31',1,1) LIKE '%locked%' AND answer(save('72','missions','31',1,'{"cancelled":true}'),'status')='locked' AND ask('71',decide_on('31',1,true)) LIKE 'refused%');
SELECT t('log: needed to complete', done('72','31') LIKE 'refused%log is missing%');
SELECT t('log: the RPIC writes it freely', run_as('72',write_log('31'))=1 AND run_as('72',$$UPDATE flight_logs SET location='y', version=7, created_by=NULL$$)=1 AND run_as('73',$$UPDATE flight_logs SET location='z'$$)=0);
SELECT t('log: its version and author cannot be set', (SELECT version=0 AND created_by=uid('72') FROM flight_logs WHERE id=rid('931')));
SELECT t('complete: only the RPIC', done('73','31') LIKE 'refused%');
SELECT t('complete: done', answer(done('72','31'),'status')='completed' AND (mi('31')).status='completed' AND answer(done('72','31'),'status')='completed');
SELECT t('complete: the records are closed', run_as('72',tick('31',4))=-1 AND run_as('72',$$UPDATE flight_logs SET location='w'$$)=0 AND run_as('72',$$DELETE FROM checklist_items$$)=0);
SELECT t('complete: the log is corrected with a reason', save('72','flight_logs','931',1,'{"location":"w"}') LIKE 'refused%' AND answer(save('72','flight_logs','931',1,'{"location":"w"}','{}','typo'),'version')='2' AND answer(save('71','flight_logs','931',2,'{"location":"v"}','{}','typo'),'version')='3');
SELECT t('complete: another member cannot correct it', save('73','flight_logs','931',3,'{"location":"u"}','{}','x') LIKE 'refused%');
SELECT t('log: is not added past the flight', add('72','flight_logs','39','V',jsonb_build_object('mission_id',rid('31'))) LIKE 'refused%');

-- ── Flown while the plan changed ──
SELECT plan('32','72'), save('73','missions','32',1,'{"title":"web"}');
SELECT t('flown: the version of the crew stays with the flight', answer(go('72','32',1,'{"objective":"phone"}'),'status')='started' AND (mi('32')).title='t' AND (mi('32')).objective='phone' AND (mi('32')).flown_version=3);
SELECT t('flown: the other is kept in the history', versions('32')='1 created, 2 changed, 3 flown' AND (SELECT data->>'title' FROM record_versions WHERE record_id=rid('32') AND number=2)='web');
SELECT t('flown: its author is told', run_as('73',format('SELECT 1 FROM alerts WHERE mission_id=%L',rid('32')))=1);
SELECT plan('33','72'), save('73','missions','33',1,'{"cancelled":true}');
SELECT t('flown: also when cancelled in the meantime', answer(go('72','33',1),'status')='started' AND (mi('33')).status='in_progress');
SELECT plan('34','72'), save('72','missions','34',1,'{"cancelled":true}');
SELECT t('start: not when known to be cancelled', go('72','34',2) LIKE 'refused%');

-- ── High risk ──
CREATE FUNCTION risky(n TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT plan(n,'72',jsonb_build_object('hira',hira(3,3))) $$;
SELECT risky('41');
SELECT t('risk: waits for the CRP', go('72','41',1) LIKE 'refused%' AND (mi('41')).status='planning');
SELECT ask('71',decide_on('41',1,false));
SELECT t('risk: a rejected one does not start', go('72','41',1) LIKE 'refused%');
SELECT ask('71',decide_on('41',1,true));
SELECT t('risk: an approval does not cover a changed HIRA', go('72','41',1,jsonb_build_object('hira',hira(5,5))) LIKE 'refused%');
SELECT t('risk: starts with the approval', answer(go('72','41',1),'status')='started' AND (mi('41')).approval='approved');
SELECT risky('42'), ask('71',decide_on('42',1,true)), save('73','missions','42',1,jsonb_build_object('hira',hira(5,5)));
SELECT t('risk: the approval of the flown version counts', (mi('42')).approval='' AND answer(go('72','42',1),'status')='started' AND (mi('42')).approval='approved' AND (mi('42')).risk=9);
SELECT risky('43');
SELECT t('offline approval: only from a CRP of the organization', go('72','43',1,'{}',jsonb_build_object('crp_id',uid('73'),'approved_at',now())) LIKE 'refused%' AND go('72','43',1,'{}',jsonb_build_object('crp_id',uid('75'),'approved_at',now())) LIKE 'refused%');
SELECT t('offline approval: starts, and says so', answer(go('72','43',1,'{}',jsonb_build_object('crp_id',uid('71'),'approved_at',now())),'status')='started' AND (mi('43')).approval='approved_offline');
SELECT t('offline approval: the RPIC cannot confirm it', ask('72',format('SELECT confirm_offline_approval(%L,true)',rid('43'))) LIKE 'refused%');
SELECT t('offline approval: the CRP confirms', ask('71',format('SELECT confirm_offline_approval(%L,true)',rid('43'))) NOT LIKE 'refused%' AND (mi('43')).approval='approved');
SELECT t('offline approval: only once', ask('71',format('SELECT confirm_offline_approval(%L,false)',rid('43'))) LIKE 'refused%');

-- ── Personal ──
SELECT add('72','missions','51','72',trip(jsonb_build_object('hira',hira(5,5))));
SELECT t('personal: flies without a CRP', answer(go('72','51',1),'status')='started' AND run_as('72',tick('51',0,'72'))=1 AND run_as('72',write_log('51','72'))=1 AND answer(done('72','51'),'status')='completed');
SELECT t('personal: the CRP cannot touch it', run_as('71',format('SELECT 1 FROM flight_logs WHERE mission_id=%L',rid('51')))=0 AND later('71','51',1) LIKE 'refused%');
SELECT t('personal: records stay in the space of their mission', add('72','missions','52','72',trip()) NOT LIKE 'refused%' AND run_as('72',tick('52',0,'V'))=-1);

-- ── Entered later ──
SELECT plan('61','72'), plan('62','72');
SELECT t('later: a pilot cannot', later('73','61',1) LIKE 'refused%' AND later('72','61',1) LIKE 'refused%');
SELECT t('later: the CRP enters a whole flight', answer(later('71','61',1),'status')='started' AND run_as('71',tick('61'))=1 AND run_as('71',write_log('61'))=1 AND answer(done('71','61'),'status')='completed');
SELECT t('later: is marked', (mi('61')).late_entry_by=uid('71') AND (mi('31')).late_entry_by IS NULL);
SELECT go('72','62',1);
SELECT t('later: the CRP finishes one that a phone started', answer(later('71','62',1),'status')='started' AND run_as('71',tick('62'))=1);
SELECT t('later: not after it is completed', later('71','31',1) LIKE 'refused%');
SELECT t('later: only with that function', run_as('71',tick('32',9))=-1);
SELECT ask('72','SELECT leave_organization()');
SELECT t('left: no access to the flights any more', run_as('72',format('UPDATE checklist_items SET remark=''x'' WHERE mission_id=%L',rid('62')))=0 AND save('72','flight_logs','931',3,'{"location":"q"}','{}','x') LIKE 'refused%');
