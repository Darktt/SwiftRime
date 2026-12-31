#pragma once
#include "rime_api.h"

static inline RimeApi *checkedRimeAPI(void) {
  RimeApi *api = rime_get_api();
  if (!api || api->data_size < 0 ||
      sizeof(api->data_size) + api->data_size <
          offsetof(RimeApi, change_page) + sizeof(api->change_page))
    return NULL;
#define REQUIRE(field) if (!api->field) return NULL
  REQUIRE(setup);
  REQUIRE(initialize);
  REQUIRE(deployer_initialize);
  REQUIRE(deploy);
  REQUIRE(join_maintenance_thread);
  REQUIRE(finalize);
  REQUIRE(create_session);
  REQUIRE(destroy_session);
  REQUIRE(find_session);
  REQUIRE(select_schema);
  REQUIRE(get_schema_list);
  REQUIRE(free_schema_list);
  REQUIRE(get_status);
  REQUIRE(free_status);
  REQUIRE(get_context);
  REQUIRE(free_context);
  REQUIRE(get_commit);
  REQUIRE(free_commit);
  REQUIRE(process_key);
  REQUIRE(clear_composition);
  REQUIRE(commit_composition);
  REQUIRE(select_candidate_on_current_page);
  REQUIRE(change_page);
#undef REQUIRE
  return api;
}

#define INITIALIZER(Type) static inline Type make##Type(void) { \
  RIME_STRUCT(Type, value); return value; \
}
INITIALIZER(RimeTraits)
INITIALIZER(RimeStatus)
INITIALIZER(RimeCommit)
INITIALIZER(RimeContext)
#undef INITIALIZER
