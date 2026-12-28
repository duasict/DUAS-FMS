-- Accounts, organizations, roles and joining.
-- c1 founds an organization, c2 to c5 join it, d1 has another one, e1 has none.
INSERT INTO auth.users(id,email) SELECT uid(w), w||'@test' FROM unnest(ARRAY['c1','c2','c3','c4','c5','d1','e1']) w;
UPDATE profiles SET name=left(email,2) WHERE email LIKE '%@test';

CREATE FUNCTION code_of(who TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT code FROM join_codes WHERE organization_id=(SELECT organization_id FROM profiles WHERE id=uid(who)) $$;
CREATE FUNCTION role_of(who TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT role FROM profiles WHERE id=uid(who) $$;
CREATE FUNCTION org_of(who TEXT) RETURNS UUID LANGUAGE sql AS $$ SELECT organization_id FROM profiles WHERE id=uid(who) $$;
CREATE FUNCTION owner_of(who TEXT) RETURNS UUID LANGUAGE sql AS $$ SELECT owner_id FROM organizations WHERE id=org_of(who) $$;
CREATE FUNCTION request_of(who TEXT) RETURNS UUID LANGUAGE sql AS $$ SELECT id FROM join_requests WHERE user_id=uid(who) ORDER BY created_at DESC, status='pending' DESC LIMIT 1 $$;
CREATE FUNCTION decide(who TEXT, yes BOOLEAN, new_role TEXT DEFAULT 'vo') RETURNS TEXT LANGUAGE sql AS $$ SELECT format('SELECT decide_join_request(%L,%L,%L)', request_of(who), yes, new_role) $$;
CREATE FUNCTION set_role(who TEXT, new_role TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT format('SELECT set_member_role(%L,%L)', uid(who), new_role) $$;
CREATE FUNCTION events(who TEXT) RETURNS TEXT LANGUAGE sql AS $$ SELECT string_agg(event, ' ' ORDER BY id) FROM membership_history WHERE user_id=uid(who) $$;

-- ── Founding ──
SELECT ask('c1', $$SELECT create_organization('Test Crew')$$), ask('d1', $$SELECT create_organization('Other Crew')$$);
SELECT t('found: the founder is owner and CRP', role_of('c1')='crp' AND owner_of('c1')=uid('c1'));
SELECT t('found: an empty name is refused', refused('e1', $$SELECT create_organization('  ')$$) AND org_of('e1') IS NULL);
SELECT t('found: a member cannot found a second one', refused('c1', $$SELECT create_organization('Again')$$));
SELECT t('found: not signed in is refused', refused('anon', $$SELECT create_organization('Ghost')$$));
SELECT t('code: is short and avoids look-alikes', code_of('c1') ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ]{4}-[2-9]{4}$');

-- ── Changing the own profile ──
SELECT t('profile: own details can be changed', run_as('e1', $$UPDATE profiles SET phone='1', unit='u' WHERE id=auth.uid()$$)=1);
SELECT t('profile: own role cannot', run_as('e1', $$UPDATE profiles SET role='crp' WHERE id=auth.uid()$$)=-1);
SELECT t('profile: own organization cannot', run_as('e1', format('UPDATE profiles SET organization_id=%L WHERE id=auth.uid()', org_of('c1')))=-1);
SELECT t('profile: leaving by editing is refused', run_as('c1', $$UPDATE profiles SET organization_id=NULL WHERE id=auth.uid()$$)=-1);
SELECT t('profile: the email only changes with the account', run_as('e1', $$UPDATE profiles SET email='x@test' WHERE id=auth.uid()$$)=-1);
UPDATE auth.users SET email='new@test' WHERE id=uid('e1');
SELECT t('profile: a confirmed new email is copied over', (SELECT email FROM profiles WHERE id=uid('e1'))='new@test');
DELETE FROM profiles WHERE id=uid('e1');
SELECT t('profile: cannot be added with an organization', run_as('e1', format('INSERT INTO profiles(id,organization_id) VALUES (auth.uid(),%L)', org_of('c1')))=-1);
INSERT INTO profiles(id,email,name) VALUES (uid('e1'),'e1@test','e1');

-- ── Joining ──
SELECT t('join: the right code shows the name', ask('c2', format('SELECT find_organization(%L)->>''name''', code_of('c1')))='Test Crew');
SELECT t('join: spaces, small letters and a missing dash are fine', ask('c2', format('SELECT find_organization(%L)->>''name''', ' '||lower(replace(code_of('c1'),'-',''))||' '))='Test Crew');
SELECT t('join: looking up does not reveal the id', ask('c2', format('SELECT find_organization(%L)', code_of('c1'))) NOT LIKE '%'||org_of('c1')||'%');
SELECT t('join: the id does not work as a code', ask('c2', format('SELECT request_to_join(%L)->>''status''', org_of('c1')))='not_found');
SELECT t('join: a request is sent', ask('c2', format('SELECT request_to_join(%L)->>''status''', code_of('c1')))='requested');
SELECT t('join: waiting is not being a member', org_of('c2') IS NULL AND run_as('c2','SELECT 1 FROM organizations')=0);
SELECT t('join: a waiting person sees the own request', run_as('c2','SELECT 1 FROM join_requests')=1);
SELECT t('join: a second request while waiting is refused', refused('c2', format('SELECT request_to_join(%L)', code_of('d1'))));
SELECT t('join: a member cannot request', refused('d1', format('SELECT request_to_join(%L)', code_of('c1'))));
SELECT t('join: the CRP sees the request', run_as('c1','SELECT 1 FROM join_requests')=1);
SELECT t('join: another CRP does not', run_as('d1','SELECT 1 FROM join_requests')=0);
SELECT t('join: another CRP cannot approve', refused('d1', decide('c2',true)));
SELECT t('join: nor reject', refused('d1', decide('c2',false)) AND run_as('c1',$$SELECT 1 FROM join_requests WHERE status='pending'$$)=1);
SELECT t('join: approving oneself is refused', refused('c2', decide('c2',true)));
SELECT t('join: requests cannot be edited directly', run_as('c2', $$UPDATE join_requests SET status='approved'$$)=-1);
SELECT t('join: approved with a role', NOT refused('c1', decide('c2',true,'pic')) AND org_of('c2')=org_of('c1') AND role_of('c2')='pic');
SELECT t('join: a request is only decided once', refused('c1', decide('c2',false)));

SELECT ask('c3', format('SELECT request_to_join(%L)', code_of('c1')));
SELECT t('join: a pilot cannot approve', refused('c2', decide('c3',true)));
SELECT t('join: rejected stays out', NOT refused('c1', decide('c3',false)) AND org_of('c3') IS NULL);
SELECT t('join: can ask again after a rejection', ask('c3', format('SELECT request_to_join(%L)->>''status''', code_of('c1')))='requested');
SELECT t('join: a request can be withdrawn', NOT refused('c3','SELECT withdraw_join_request()') AND refused('c1', decide('c3',true)) AND org_of('c3') IS NULL);

-- ── The code ──
SELECT t('code: a pilot cannot see it', run_as('c2','SELECT 1 FROM join_codes')=0);
SELECT t('code: a pilot cannot change it', refused('c2','SELECT new_join_code()'));
CREATE TEMP TABLE old_code AS SELECT code_of('c1') AS code;
SELECT ask('c3', format('SELECT request_to_join(%L)', code_of('c1')));
SELECT t('code: the CRP gets a new one', ask('c1','SELECT new_join_code()')=code_of('c1') AND code_of('c1')<>(SELECT code FROM old_code));
SELECT t('code: only one is active', (SELECT count(*) FROM join_codes WHERE organization_id=org_of('c1'))=1);
SELECT t('code: the old one stops at once', ask('e1', format('SELECT find_organization(%L)->>''status''', (SELECT code FROM old_code)))='not_found');
SELECT t('code: a request already sent can still be approved', NOT refused('c1', decide('c3',true,'pic')) AND org_of('c3')=org_of('c1'));
SELECT ask('e1', $$SELECT find_organization('AAAA-2222')$$), ask('e1', $$SELECT request_to_join('AAAA-2223')$$), ask('e1', $$SELECT find_organization('AAAA-2224')$$), ask('e1', $$SELECT find_organization('')$$);
SELECT t('code: five wrong guesses block, also for the right one', ask('e1', format('SELECT find_organization(%L)->>''status''', code_of('c1')))='blocked');
SELECT t('code: and for sending a request', ask('e1', format('SELECT request_to_join(%L)->>''status''', code_of('c1')))='blocked' AND request_of('e1') IS NULL);
SELECT t('code: others are not blocked by that', ask('c4', format('SELECT find_organization(%L)->>''status''', code_of('c1')))='found');
SELECT t('code: guesses cannot be wiped by the guesser', run_as('e1','DELETE FROM join_guesses')=-1);
UPDATE join_guesses SET guessed_at=now()-interval '16 minutes';
SELECT t('code: the block ends', ask('e1', format('SELECT find_organization(%L)->>''status''', code_of('c1')))='found');

-- ── Roles ──
SELECT ask('c4', format('SELECT request_to_join(%L)', code_of('c1'))), ask('c5', format('SELECT request_to_join(%L)', code_of('c1')));
SELECT t('roles: the owner makes a CRP', NOT refused('c1', set_role('c2','crp')) AND role_of('c2')='crp');
SELECT t('roles: a CRP cannot approve someone as CRP', refused('c2', decide('c4',true,'crp')) AND org_of('c4') IS NULL);
SELECT t('roles: a CRP approves others', NOT refused('c2', decide('c4',true,'gcs')) AND role_of('c4')='gcs');
SELECT t('roles: the owner may approve someone as CRP', NOT refused('c1', decide('c5',true,'crp')) AND role_of('c5')='crp');
SELECT t('roles: a CRP cannot make a CRP', refused('c2', set_role('c4','crp')) AND role_of('c4')='gcs');
SELECT t('roles: a CRP cannot take it away', refused('c2', set_role('c5','vo')) AND role_of('c5')='crp');
SELECT t('roles: a CRP cannot change the owner', refused('c2', set_role('c1','vo')) AND role_of('c1')='crp');
SELECT t('roles: a CRP sets the other roles', NOT refused('c2', set_role('c4','tech')) AND role_of('c4')='tech');
SELECT t('roles: a pilot sets none', refused('c3', set_role('c4','vo')) AND role_of('c4')='tech');
SELECT t('roles: not in another organization', refused('d1', set_role('c4','vo')) AND role_of('c4')='tech');
SELECT t('roles: an unknown role is refused', refused('c1', set_role('c4','boss')) AND role_of('c4')='tech');
SELECT t('roles: the owner stays CRP', refused('c1', set_role('c1','vo')) AND role_of('c1')='crp');

-- ── Ownership ──
SELECT t('owner: a CRP cannot take it', refused('c2', format('SELECT transfer_ownership(%L)', uid('c2'))));
SELECT t('owner: not by editing the organization', run_as('c2', $$UPDATE organizations SET owner_id=auth.uid()$$)=-1);
SELECT t('owner: not to someone outside', refused('c1', format('SELECT transfer_ownership(%L)', uid('d1'))));
SELECT t('owner: cannot leave', refused('c1','SELECT leave_organization()') AND org_of('c1') IS NOT NULL);
SELECT t('owner: transfers it to a pilot, who becomes CRP', NOT refused('c1', format('SELECT transfer_ownership(%L)', uid('c3'))) AND owner_of('c1')=uid('c3') AND role_of('c3')='crp');
SELECT t('owner: the former one stays CRP, without the owner''s rights', role_of('c1')='crp' AND refused('c1', set_role('c2','vo')));
SELECT t('owner: the new one can change the former', NOT refused('c3', set_role('c1','pic')) AND role_of('c1')='pic');

-- ── Settings ──
SELECT t('settings: a CRP renames the organization', run_as('c2', $$UPDATE organizations SET name='Renamed'$$)=1);
SELECT t('settings: a pilot cannot', run_as('c1', $$UPDATE organizations SET name='No'$$)=0);
SELECT t('settings: only the own organization changed', (SELECT name FROM organizations WHERE id=org_of('d1'))='Other Crew');
SELECT t('settings: nobody adds or deletes one directly', run_as('c3', $$DELETE FROM organizations$$)=-1 AND run_as('e1', $$INSERT INTO organizations(name,owner_id) VALUES ('x',auth.uid())$$)=-1);

-- ── Leaving ──
SELECT t('leave: a CRP cannot remove a CRP', refused('c2', format('SELECT remove_member(%L)', uid('c5'))) AND org_of('c5') IS NOT NULL);
SELECT t('leave: nor the owner', refused('c2', format('SELECT remove_member(%L)', uid('c3'))));
SELECT t('leave: a pilot removes nobody', refused('c1', format('SELECT remove_member(%L)', uid('c4'))));
SELECT t('leave: a CRP removes a member', NOT refused('c2', format('SELECT remove_member(%L)', uid('c4'))) AND org_of('c4') IS NULL AND role_of('c4')='vo');
SELECT t('leave: the owner removes a CRP', NOT refused('c3', format('SELECT remove_member(%L)', uid('c5'))) AND org_of('c5') IS NULL AND role_of('c5')='vo');
SELECT t('leave: a removed member sees nothing', run_as('c4','SELECT 1 FROM organizations')=0 AND run_as('c4','SELECT 1 FROM profiles')=1);
SELECT t('leave: and needs approval again', ask('c4', format('SELECT request_to_join(%L)->>''status''', code_of('c3')))='requested' AND org_of('c4') IS NULL);
SELECT t('leave: a member leaves', NOT refused('c1','SELECT leave_organization()') AND org_of('c1') IS NULL AND role_of('c1')='vo');
SELECT t('leave: without an organization there is nothing to leave', refused('c1','SELECT leave_organization()'));
SELECT t('found: a waiting request ends when founding one', NOT refused('c4', $$SELECT create_organization('Solo')$$) AND refused('c3', decide('c4',true)) AND role_of('c4')='crp');

-- ── History ──
SELECT t('history: joining and removal are kept', events('c4')='requested approved role_changed removed requested withdrawn founded');
SELECT t('history: founding, transfer and leaving are kept', events('c1')='founded role_changed left');
SELECT t('history: the transfer names the new owner', events('c3') LIKE '%ownership_transferred%');
SELECT t('history: a new code is kept, without the code', EXISTS (SELECT 1 FROM membership_history h WHERE event='code_changed' AND actor_name='c1') AND NOT EXISTS (SELECT 1 FROM membership_history h, old_code o WHERE h::text LIKE '%'||o.code||'%'));
SELECT t('history: says who did it', EXISTS (SELECT 1 FROM membership_history WHERE event='removed' AND person_name='c4' AND actor_name='c2'));
SELECT t('history: a CRP reads only the own one', run_as('c2','SELECT 1 FROM membership_history')=(SELECT count(*) FROM membership_history WHERE organization_id=org_of('c2')) AND run_as('c2','SELECT 1 FROM membership_history')>0);
SELECT ask('e1', format('SELECT request_to_join(%L)', code_of('c2'))), ask('c2', decide('e1',true));
SELECT t('history: a member who is not a CRP cannot read it', org_of('e1')=org_of('c2') AND run_as('e1','SELECT 1 FROM membership_history')=0);
SELECT t('history: nobody changes it', run_as('c3', $$UPDATE membership_history SET event='left'$$)=-1 AND run_as('c3','DELETE FROM membership_history')=-1 AND run_as('c3', format($$INSERT INTO membership_history(organization_id,event) VALUES (%L,'left')$$, org_of('c3')))=-1);

-- ── Every organization has exactly one owner, who is a CRP in it ──
SELECT t('every owner is a CRP of the own organization', NOT EXISTS (SELECT 1 FROM organizations o LEFT JOIN profiles p ON p.id=o.owner_id AND p.organization_id=o.id AND p.role='crp' WHERE p.id IS NULL));
SELECT t('no function is open to people who are not signed in', NOT EXISTS (SELECT 1 FROM pg_proc WHERE pronamespace='public'::regnamespace AND prosecdef AND prorettype<>'trigger'::regtype AND proname<>'my_org_id' AND has_function_privilege('anon', oid, 'EXECUTE')));
