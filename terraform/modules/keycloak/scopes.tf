locals {
  default_client_scopes = [
    "profile",
    "email",
    "roles",
    "web-origins",
    "acr",
    "basic",
  ]

  optional_client_scopes = [
    "address",
    "phone",
    "offline_access",
    "organization",
    "microprofile-jwt",
  ]
}

data "keycloak_openid_client_scope" "roles" {
  realm_id = keycloak_realm.realm.id
  name     = "roles"
}

resource "keycloak_generic_role_mapper" "roles_scope_admins" {
  realm_id        = keycloak_realm.realm.id
  client_scope_id = data.keycloak_openid_client_scope.roles.id
  role_id         = keycloak_role.admins.id
}
