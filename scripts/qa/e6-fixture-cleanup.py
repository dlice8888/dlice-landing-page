import os, sys, json, requests, psycopg
from psycopg import sql

PROJECT = "higoadrzxnhzbbwhdbmh"
BASE = os.environ["STAGING_SUPABASE_URL"].rstrip("/")
KEY = os.environ["STAGING_SUPABASE_SERVICE_ROLE_KEY"]
ACTION = os.environ["ACTION"]
VERIFIED_IDS = [
  "58393cd0-3f47-4252-91cc-eed737e5f810",
  "9d115796-2969-4ad6-b2a0-0f571ba6724d",
  "3b7fe6b9-ef48-4924-a1f2-03dfab26b0e7",
  "f7ee8426-a771-4848-8582-354b7b5d082e",
  "2e405d26-37d8-4820-b2d6-68e7260b458c",
  "6210a455-0888-462f-acdc-b69e4a896d63",
  "7613a27c-d8af-4a69-a225-4c1ee8b290af",
  "1dcf3ddc-7218-42e6-a547-90733c642d56",
  "93a1f5c1-4680-4fc0-9d0b-0bd133300cb8",
  "666225eb-34d1-482e-8ccd-6a87742ed70d",
  "22367e89-f37b-42b0-93ff-dd23fd89fe28",
  "4211d1ef-0d55-449d-bfb6-23c3d0f8b2c6",
  "d7e34126-5ae7-4295-b9b4-086b9a57d7ce",
  "5d1a8e94-1b6b-4154-9ccc-1dadf7b5f34c",
  "5109d77f-b274-4e47-a84b-8fc1beca922c",
  "e694ac7f-9ce3-4967-8b16-0c0ce94bfb8e",
  "98aa3773-45ec-4822-8e74-5e07caed3e36",
  "6b373af4-36a1-4804-968a-c91bf6555566",
  "2ede472f-6bad-430b-b7bc-2c0eccd6595c",
  "db7fa767-b03f-42b2-bd4c-c3ef27631863",
  "99c0dc2a-a4f3-46a9-aa82-385b2851a02a",
  "bcba07a1-c732-4136-beac-1c1731c53934",
  "f1bcd0c7-0650-4d22-8b8b-ff5987080768",
  "1ccf53ce-a088-47f7-a2f4-ce1548726f2c",
  "4bce450e-0017-4ea8-879d-6df9adfeea12",
  "cbe4dc00-303d-4c61-813b-0c35dca918b4",
  "dc8f8e01-f69f-4a44-a89a-90756597c6f4",
  "d5d5faf1-5800-43c5-b919-f4166a80896a",
  "64c926af-331d-4659-bd93-33ec29d3af18",
  "30d7a811-265e-4ab6-8ef2-2f8ebc03a594",
  "0e2dedea-b1a9-4d64-ae23-fd606388b0ba",
  "995566fb-806d-4784-8fae-724245ac8d07",
  "4d859fb4-bb15-4636-b32d-16486b905c35",
  "8124840b-2fb1-4e41-a20f-6bdd564529a5",
  "8915371d-fa23-4f38-ae5b-2add7e41e480",
  "e4133d6e-0124-49f9-a834-c706c7dc1105",
  "cb729275-5d56-439a-b38d-b852619feafa",
  "45ce2ffc-57db-4a56-b146-abb93c202b5e",
  "756f0d4a-99b5-4583-afc5-109f6214dd26",
  "589ffbec-fc0e-4d47-9f07-88185e30a76e",
  "2d32597a-6365-4dc2-bfd9-ef6fccdda662",
  "fbcbb221-12a3-49f5-bf68-2e3135b7b92d",
  "51de8b46-e769-45b0-be0d-662621c40374",
  "ff349a24-87e7-48da-a914-928602c38b51",
  "aa7d9472-ae29-45bb-b899-2649f594f512",
  "90d2335b-92ba-432d-b714-7f66f48aca73",
  "9c30ba81-6f63-4701-a91d-09e903946a19",
  "f50d08c7-cae4-417b-a8c7-95ec7493a036",
  "1568d2d3-b529-449f-8480-146737ac1641",
  "4c0197ba-c4d8-42dc-b7ef-12b0392a1a17",
  "3ebc6c77-913e-4719-bf98-bbb8d3a7c9de",
  "298534b5-9b17-457d-9d27-e26783383612",
  "5d3bd454-f5c5-40f9-b44d-289969e1dcf2",
  "243c3ff7-215a-44d4-9aea-fc026560074a",
  "bf052e70-dbaa-4813-a051-87b2612fc4a6",
  "e0263c6e-2d07-49ad-a7b0-eda494467180",
  "5d9f424f-773b-4b60-93ff-4b434ad5c89c",
  "e68b6ec9-ef8c-4c99-8dc7-8ba4cf4d54a3",
  "d7520d8b-bc4c-4953-a555-18ebe5251aba",
  "604a440f-92a9-4d82-b135-9e23c3d9c735",
  "21d8dd6c-eca6-42d0-a533-4517e24b0d56",
  "90d66715-c506-4fe9-ac00-3089139ec977",
  "9d1cd79c-2524-482e-b325-6e42e3f3f958",
  "7fcfe7ba-5ca8-4c31-935e-8c99abbe47c1",
  "2afb876a-fdb0-4095-977d-75d9a7f47741",
  "eb186258-ea13-4fd6-b089-eecfa1a25c80",
  "011e70a4-29c4-4ffa-b4d7-3d2279072ec2",
  "a5e81f76-8f92-4cdc-bcf2-942426b454e2",
  "395d96cd-3591-4db1-a2da-69bcfa650e4c",
  "2ee0f563-3bfe-4bf3-8611-b5cad467ce49",
  "5cbed0ac-d511-4a8b-98ae-c7a8929e1d31",
  "63bf4e58-9aa7-4386-930d-cd3bc3d7e827"
]

with psycopg.connect(os.environ["STAGING_DATABASE_URL"], autocommit=True) as conn:
    with conn.cursor() as cur:
        cur.execute("select id::text,email from auth.users where id = any(%s::uuid[]) order by email", (VERIFIED_IDS,))
        users = cur.fetchall()
        ids = [u[0] for u in users]
        if not set(ids).issubset(set(VERIFIED_IDS)):
            raise SystemExit("FAIL CLOSED: database returned an ID outside the verified allowlist")
        invalid_identity = [(uid, email) for uid, email in users
                            if not (email.startswith("qa_res_e6_approver_") or email.startswith("qa_res_e6_cashier_"))
                            or not email.endswith("@accounts.dlice.internal")]
        if invalid_identity:
            raise SystemExit("FAIL CLOSED: UUID/email identity mismatch in E6 allowlist; no deletion attempted")
        if len(set(ids)) != len(ids):
            raise SystemExit("FAIL CLOSED: duplicate user IDs in verified allowlist")
        if len(users) != 72 or set(ids) != set(VERIFIED_IDS):
            raise SystemExit(f"FAIL CLOSED: expected all 72 verified accounts present; found {len(users)}. No deletion attempted.")
        cur.execute("select count(*) from auth.users")
        total_users = cur.fetchone()[0]
        if total_users != 81:
            raise SystemExit(f"FAIL CLOSED: expected staging baseline auth.users=81 before cleanup; found {total_users}. Reconcile baseline first.")
        print(f"ALLOWLIST: 72 fixed UUIDs; currently present: {len(users)}; previously absent: {72-len(users)}")

        cur.execute("""
          select n.nspname,c.relname,a.attname,
                 pg_catalog.pg_get_constraintdef(f.oid),
                 f.confdeltype
          from pg_constraint f
          join pg_class c on c.oid=f.conrelid
          join pg_namespace n on n.oid=c.relnamespace
          join pg_attribute a on a.attrelid=c.oid and a.attnum=f.conkey[1]
          where f.contype='f' and f.confrelid='auth.users'::regclass
            and n.nspname not in ('pg_catalog','information_schema')
          order by n.nspname,c.relname,a.attname
        """)
        fks = cur.fetchall()
        inventory = []
        blockers = []
        for schema, table, column, definition, delete_action in fks:
            query = sql.SQL("select count(*) from {}.{} where {} = any(%s::uuid[])").format(
                sql.Identifier(schema), sql.Identifier(table), sql.Identifier(column))
            cur.execute(query, (ids,))
            count = cur.fetchone()[0]
            if count:
                inventory.append({"table": f"{schema}.{table}", "column": column,
                                  "rows": count, "fk": definition})
                # r = RESTRICT, a = NO ACTION. Keep SET NULL/CASCADE semantics intact.
                if delete_action in ("r", "a"):
                    blockers.append({"table": f"{schema}.{table}", "column": column,
                                     "rows": count, "fk": definition})
        print("TARGET ACCOUNTS:", len(users))
        print("RELATED FK ROW COUNTS:")
        print(json.dumps(inventory, indent=2))
        print("RESTRICT / NO ACTION BLOCKERS:")
        print(json.dumps(blockers, indent=2))
        print("AUDIT LOGS ARE NOT DELETED; FK ON DELETE SET NULL is retained.")

        # Auth deletion cascades to admin_profiles; inspect downstream references too.
        cur.execute("""
          select n.nspname,c.relname,a.attname,
                 pg_catalog.pg_get_constraintdef(f.oid), f.confdeltype
          from pg_constraint f
          join pg_class c on c.oid=f.conrelid
          join pg_namespace n on n.oid=c.relnamespace
          join pg_attribute a on a.attrelid=c.oid and a.attnum=f.conkey[1]
          where f.contype='f' and f.confrelid='public.admin_profiles'::regclass
            and n.nspname='public'
          order by n.nspname,c.relname,a.attname
        """)
        profile_fks = cur.fetchall()
        profile_blockers = []
        profile_inventory = []
        for schema, table, column, definition, delete_action in profile_fks:
            query = sql.SQL("select count(*) from {}.{} where {} = any(%s::uuid[])").format(
                sql.Identifier(schema), sql.Identifier(table), sql.Identifier(column))
            cur.execute(query, (ids,))
            count = cur.fetchone()[0]
            if count:
                profile_inventory.append({"table": f"{schema}.{table}", "column": column, "rows": count, "fk": definition})
                if delete_action in ("r", "a"):
                    profile_blockers.append({"table": f"{schema}.{table}", "column": column, "rows": count, "fk": definition})
        print("ADMIN PROFILE DEPENDENCIES:")
        print(json.dumps(profile_inventory, indent=2))
        print("ADMIN PROFILE RESTRICT / NO ACTION BLOCKERS:")
        print(json.dumps(profile_blockers, indent=2))

        if ACTION == "delete_accounts" and (blockers or profile_blockers):
            raise SystemExit("FAIL CLOSED: Auth/admin_profiles dependency graph still has RESTRICT/NO ACTION rows. No account deletion attempted.")

        if ACTION == "dry_run":
            print("DRY RUN COMPLETE — no data changed.")
            sys.exit(0)
        if blockers:
            raise SystemExit("FAIL CLOSED: dependent rows remain. No account was deleted. Classify and clean E6-owned rows first.")

        # Deliberate release interlock: FK clearance alone is NOT proof that
        # E6-owned POS/Finance records have been safely cleaned and provenance
        # preserved. Keep Auth deletion disabled until a separate, tested,
        # idempotent transaction-cleanup implementation is reviewed.
        raise SystemExit(
            "FAIL CLOSED: Auth deletion is intentionally disabled. "
            "E6 POS/Finance dependency cleanup and provenance-preserving "
            "reconciliation are not implemented and verified yet. "
            "No Auth users were deleted."
        )

# Unreachable until the release interlock above is replaced after E6 cleanup acceptance.
headers = {"apikey": KEY, "Authorization": f"Bearer {KEY}", "Content-Type": "application/json"}
deleted = 0
for uid, email in users:
    response = requests.delete(f"{BASE}/auth/v1/admin/users/{uid}", headers=headers, timeout=30)
    if response.status_code not in (200, 204):
        raise SystemExit(f"Auth Admin delete failed for {email}: HTTP {response.status_code} {response.text[:300]}")
    deleted += 1
print(f"Auth Admin API deleted {deleted} accounts in this run; already-absent allowlist IDs are treated as completed.")

with psycopg.connect(os.environ["STAGING_DATABASE_URL"], autocommit=True) as conn:
    with conn.cursor() as cur:
        cur.execute("select count(*) from auth.users")
        remaining = cur.fetchone()[0]
        cur.execute("select count(*) from auth.users where id = any(%s::uuid[])", (VERIFIED_IDS,))
        leftovers = cur.fetchone()[0]
        if remaining != 9 or leftovers != 0:
            raise SystemExit(f"POSTCHECK FAILED: auth.users={remaining}, E6 leftovers={leftovers}; expected 9 and 0")
        print(f"VERIFIED: deleted=72, auth.users_remaining={remaining}, E6_leftovers={leftovers}")
