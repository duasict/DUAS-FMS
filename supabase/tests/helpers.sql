-- What the test files share.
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
-- Runs a statement as a user and returns its first value as text, or "refused:"
-- and the reason.
CREATE FUNCTION ask(who TEXT, stmt TEXT) RETURNS TEXT LANGUAGE plpgsql AS $$
DECLARE answer TEXT;
BEGIN
  PERFORM set_config('test.uid', CASE WHEN who='anon' THEN '' ELSE '00000000-0000-0000-0000-0000000000'||who END, true);
  EXECUTE 'SET LOCAL ROLE ' || CASE WHEN who='anon' THEN 'anon' ELSE 'authenticated' END;
  BEGIN EXECUTE stmt INTO answer;
  EXCEPTION WHEN insufficient_privilege OR raise_exception OR check_violation OR unique_violation
    OR not_null_violation OR foreign_key_violation OR invalid_parameter_value THEN
    answer := 'refused: ' || SQLERRM;
  END;
  RESET ROLE; RETURN answer;
END $$;
CREATE FUNCTION refused(who TEXT, stmt TEXT) RETURNS BOOLEAN LANGUAGE sql AS $$ SELECT ask(who, stmt) LIKE 'refused: %' $$;
CREATE FUNCTION uid(who TEXT) RETURNS UUID LANGUAGE sql IMMUTABLE AS $$ SELECT ('00000000-0000-0000-0000-0000000000'||who)::uuid $$;
-- Whether a statement is refused for the database owner too.
CREATE FUNCTION refused_here(stmt TEXT) RETURNS BOOLEAN LANGUAGE plpgsql AS $$
BEGIN EXECUTE stmt; RETURN false;
EXCEPTION WHEN insufficient_privilege OR raise_exception OR check_violation THEN RETURN true; END $$;
-- Looks again, so that it sees what the same statement just changed.
CREATE FUNCTION now_true(condition TEXT) RETURNS BOOLEAN LANGUAGE plpgsql AS $$
DECLARE answer BOOLEAN; BEGIN EXECUTE 'SELECT ' || condition INTO answer; RETURN answer; END $$;
