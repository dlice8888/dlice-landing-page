begin;
select plan(28);
select ok(to_regprocedure('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)') is not null,
 'employee lifecycle RPC exists');
select ok(not (select prosecdef from pg_proc where oid='public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure),
 'employee lifecycle RPC uses SECURITY INVOKER');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_lifecycle_actor_not_active%','lifecycle actor must have an active admin profile');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%p_actor_user_id=p_employee_user_id and p_event_type in%','self-approval is rejected for privileged lifecycle events');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_transfer_requires_different_target_branch%','transfer requires a different target branch');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_position_change_requires_different_position%','position change requires a different position');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_pending_timesheets_block_transfer%','pending timesheets block transfer');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%update public.branch_assignments ba set employment_status=''inactive''%','transfer closes the prior branch assignment');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%insert into public.branch_assignments%','transfer creates a new effective branch assignment');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%status=''approved'' for update%','leave transitions require an approved leave request');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_approved_leave_period_mismatch%','leave start date must fall within the approved leave period');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_leave_not_open%','leave end requires the employee to be on leave');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_leave_return_date_invalid%','return date must be after the approved leave end');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_offboarding_not_eligible%','offboarding request requires an active employee');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%v_record.employment_status<>''offboarding_pending''%','termination requires a prior offboarding request');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%independent_offboarding_approver_required%','termination requires an approver distinct from the requester');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_pending_timesheets_block_termination%','pending timesheets block termination');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_open_leave_blocks_termination%','open leave blocks termination');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_cannot_revoke_last_tenant_owner%','the final tenant owner cannot be terminated');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%update public.tenant_memberships set status=''revoked''%','termination revokes only the selected tenant membership');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_employee_not_terminated%','reactivation requires a terminated employee');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_auth_profile_must_be_reactivated_first%','reactivation requires an independently reactivated Auth profile');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%hr_revoked_tenant_membership_not_found%','reactivation requires an existing revoked tenant membership');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%insert into public.hr_employee_lifecycle_events%','every lifecycle transition appends an immutable event');
select like(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)),
 '%insert into public.admin_audit_logs%','every lifecycle transition writes an audit record');
select ok(not has_function_privilege('anon','public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)','EXECUTE'),
 'anon cannot execute lifecycle RPC');
select ok(not has_function_privilege('authenticated','public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)','EXECUTE'),
 'authenticated cannot execute lifecycle RPC');
select ok(has_function_privilege('service_role','public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)','EXECUTE'),
 'service role can execute lifecycle RPC');
select * from finish();
rollback;
