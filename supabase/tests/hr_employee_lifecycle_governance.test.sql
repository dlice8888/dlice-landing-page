begin;
select plan(28);
select ok(to_regprocedure('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)') is not null,
 'employee lifecycle RPC exists');
select ok(not (select prosecdef from pg_proc where oid='public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure),
 'employee lifecycle RPC uses SECURITY INVOKER');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_lifecycle_actor_not_active%', 'lifecycle actor must have an active admin profile');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%p_actor_user_id=p_employee_user_id and p_event_type in%', 'self-approval is rejected for privileged lifecycle events');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_transfer_requires_different_target_branch%', 'transfer requires a different target branch');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_position_change_requires_different_position%', 'position change requires a different position');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_pending_timesheets_block_transfer%', 'pending timesheets block transfer');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%update public.branch_assignments ba set employment_status=''inactive''%', 'transfer closes the prior branch assignment');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%insert into public.branch_assignments%', 'transfer creates a new effective branch assignment');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%status=''approved'' for update%', 'leave transitions require an approved leave request');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_approved_leave_period_mismatch%', 'leave start date must fall within the approved leave period');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_leave_not_open%', 'leave end requires the employee to be on leave');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_leave_return_date_invalid%', 'return date must be after the approved leave end');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_offboarding_not_eligible%', 'offboarding request requires an active employee');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%v_record.employment_status<>''offboarding_pending''%', 'termination requires a prior offboarding request');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%independent_offboarding_approver_required%', 'termination requires an approver distinct from the requester');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_pending_timesheets_block_termination%', 'pending timesheets block termination');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_open_leave_blocks_termination%', 'open leave blocks termination');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_cannot_revoke_last_tenant_owner%', 'the final tenant owner cannot be terminated');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%update public.tenant_memberships set status=''revoked''%', 'termination revokes only the selected tenant membership');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_employee_not_terminated%', 'reactivation requires a terminated employee');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_auth_profile_must_be_reactivated_first%', 'reactivation requires an independently reactivated Auth profile');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%hr_revoked_tenant_membership_not_found%', 'reactivation requires an existing revoked tenant membership');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%insert into public.hr_employee_lifecycle_events%', 'every lifecycle transition appends an immutable event');
select ok(lower(pg_get_functiondef('public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)'::regprocedure)) like '%insert into public.admin_audit_logs%', 'every lifecycle transition writes an audit record');
select ok(not has_function_privilege('anon','public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)','EXECUTE'),
 'anon cannot execute lifecycle RPC');
select ok(not has_function_privilege('authenticated','public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)','EXECUTE'),
 'authenticated cannot execute lifecycle RPC');
select ok(has_function_privilege('service_role','public.hr_apply_employee_lifecycle_event(uuid,uuid,text,date,uuid,uuid,uuid,text,text,uuid)','EXECUTE'),
 'service role can execute lifecycle RPC');
select * from finish();
rollback;
