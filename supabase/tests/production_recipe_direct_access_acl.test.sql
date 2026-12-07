-- Confidential recipe/BOM and raw-material consumption tables are not direct Data API surfaces.
begin;
create extension if not exists pgtap with schema extensions;
select plan(5);

select ok(
  not has_table_privilege('anon','public.recipes','SELECT')
  and not has_table_privilege('anon','public.recipes','INSERT')
  and not has_table_privilege('anon','public.recipes','UPDATE')
  and not has_table_privilege('anon','public.recipes','DELETE')
  and not has_table_privilege('authenticated','public.recipes','SELECT')
  and not has_table_privilege('authenticated','public.recipes','INSERT')
  and not has_table_privilege('authenticated','public.recipes','UPDATE')
  and not has_table_privilege('authenticated','public.recipes','DELETE'),
  'recipe headers are not directly accessible to anon or authenticated'
);
select ok(
  not has_table_privilege('anon','public.recipe_ingredients','SELECT')
  and not has_table_privilege('anon','public.recipe_ingredients','INSERT')
  and not has_table_privilege('anon','public.recipe_ingredients','UPDATE')
  and not has_table_privilege('anon','public.recipe_ingredients','DELETE')
  and not has_table_privilege('authenticated','public.recipe_ingredients','SELECT')
  and not has_table_privilege('authenticated','public.recipe_ingredients','INSERT')
  and not has_table_privilege('authenticated','public.recipe_ingredients','UPDATE')
  and not has_table_privilege('authenticated','public.recipe_ingredients','DELETE'),
  'recipe ingredient composition is not directly accessible to anon or authenticated'
);
select ok(
  not has_table_privilege('anon','public.recipe_substitutions','SELECT')
  and not has_table_privilege('anon','public.recipe_substitutions','INSERT')
  and not has_table_privilege('anon','public.recipe_substitutions','UPDATE')
  and not has_table_privilege('anon','public.recipe_substitutions','DELETE')
  and not has_table_privilege('authenticated','public.recipe_substitutions','SELECT')
  and not has_table_privilege('authenticated','public.recipe_substitutions','INSERT')
  and not has_table_privilege('authenticated','public.recipe_substitutions','UPDATE')
  and not has_table_privilege('authenticated','public.recipe_substitutions','DELETE'),
  'recipe substitutions are not directly accessible to anon or authenticated'
);
select ok(
  not has_table_privilege('anon','public.production_batches','SELECT')
  and not has_table_privilege('anon','public.production_batches','INSERT')
  and not has_table_privilege('anon','public.production_batches','UPDATE')
  and not has_table_privilege('anon','public.production_batches','DELETE')
  and not has_table_privilege('authenticated','public.production_batches','SELECT')
  and not has_table_privilege('authenticated','public.production_batches','INSERT')
  and not has_table_privilege('authenticated','public.production_batches','UPDATE')
  and not has_table_privilege('authenticated','public.production_batches','DELETE'),
  'production batch records are accessed only through authorized server actions'
);
select ok(
  not has_table_privilege('anon','public.production_consumptions','SELECT')
  and not has_table_privilege('anon','public.production_consumptions','INSERT')
  and not has_table_privilege('anon','public.production_consumptions','UPDATE')
  and not has_table_privilege('anon','public.production_consumptions','DELETE')
  and not has_table_privilege('authenticated','public.production_consumptions','SELECT')
  and not has_table_privilege('authenticated','public.production_consumptions','INSERT')
  and not has_table_privilege('authenticated','public.production_consumptions','UPDATE')
  and not has_table_privilege('authenticated','public.production_consumptions','DELETE'),
  'raw-material consumption records are not directly accessible to anon or authenticated'
);

select * from finish();
rollback;
