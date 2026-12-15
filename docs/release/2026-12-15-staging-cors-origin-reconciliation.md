# Staging CORS Origin Reconciliation

## Canonical origin evidence

The Vercel project `dlice-landing-page` lists the following verified project domain with `gitBranch=staging`:

`https://dlice-landing-page-git-staging-dlice8888-7332.vercel.app`

The previous CORS probe used a generated deployment preview hostname, not the stable domain explicitly attached to the Staging Git branch.

## Change

- `dlice-orders` adds this exact origin only when `SUPABASE_URL` equals the Staging project URL `https://higoadrzxnhzbbwhdbmh.supabase.co`.
- Production and other Supabase projects do not add the Staging origin.
- All other origins remain exact-match values from `DLICE_ALLOWED_ORIGINS`.
- Foreign origins remain rejected with HTTP 403 and no ACAO; requests without Origin receive no fallback ACAO.
- The runtime probe now tests the verified Staging branch domain.

## Acceptance and release limits

The workflow must return an allowed 2xx response with exact ACAO for the verified Staging domain, 403/no ACAO for a foreign origin, and no ACAO for absent Origin. This code change alone is not runtime proof: deploy the Edge Function to Staging and obtain a passing runtime probe before marking CORS accepted. Production deployment is explicitly out of scope.
