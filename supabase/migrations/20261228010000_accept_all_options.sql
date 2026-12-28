-- The apps offer choices that these columns refused, so such a record could
-- never be saved. The lists are in shared/options.json.
-- Safe to run more than once.

ALTER TABLE public.maintenance_logs
  DROP CONSTRAINT IF EXISTS maintenance_logs_maintenance_type_check,
  ADD CONSTRAINT maintenance_logs_maintenance_type_check
    CHECK (maintenance_type IN ('scheduled', 'unscheduled', 'post-incident', 'inspection')),
  DROP CONSTRAINT IF EXISTS maintenance_logs_airworthiness_status_check,
  ADD CONSTRAINT maintenance_logs_airworthiness_status_check
    CHECK (airworthiness_status IN ('serviceable', 'under_maintenance', 'unserviceable'));

ALTER TABLE public.incident_reports
  DROP CONSTRAINT IF EXISTS incident_reports_severity_check,
  ADD CONSTRAINT incident_reports_severity_check
    CHECK (severity IN ('minor', 'moderate', 'serious', 'fatal'));
