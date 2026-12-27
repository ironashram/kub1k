locals {
  clients = {
    grafana = {
      name          = "Grafana"
      root_url      = "https://grafana.${var.internal_domain}"
      redirect_uris = ["https://grafana.${var.internal_domain}/login/generic_oauth"]
      web_origins   = ["+"]
    }
    argocd = {
      name     = "ArgoCD"
      root_url = "https://argocd.${var.internal_domain}"
      redirect_uris = [
        "https://argocd.${var.internal_domain}/auth/callback",
        "http://localhost:8085/auth/callback",
      ]
      web_origins = ["+"]
    }
    headlamp = {
      name          = "Headlamp"
      root_url      = "https://k8s.${var.internal_domain}"
      redirect_uris = ["https://k8s.${var.internal_domain}/oidc-callback"]
      web_origins   = ["+"]
    }
    oauth2-proxy = {
      name          = "oauth2-proxy"
      root_url      = "https://oauth2-proxy.${var.internal_domain}"
      redirect_uris = ["https://oauth2-proxy.${var.internal_domain}/oauth2/callback"]
      web_origins   = ["+"]
    }
    vault = {
      name     = "Vault"
      root_url = "https://vault.${var.external_domain}"
      redirect_uris = [
        "https://vault.${var.external_domain}/ui/vault/auth/oidc/oidc/callback",
        "https://vault.${var.external_domain}/v1/auth/oidc/callback",
        "http://localhost:8250/oidc/callback",
      ]
      web_origins = ["+"]
    }
  }
}

resource "keycloak_openid_client" "service" {
  for_each = local.clients

  realm_id  = keycloak_realm.realm.id
  client_id = each.key
  name      = each.value.name

  enabled                      = true
  access_type                  = "CONFIDENTIAL"
  standard_flow_enabled        = true
  direct_access_grants_enabled = false
  full_scope_allowed           = false

  root_url            = each.value.root_url
  base_url            = "/"
  valid_redirect_uris = each.value.redirect_uris
  web_origins         = each.value.web_origins
  admin_url           = each.value.root_url
}

resource "keycloak_client_scope_assignments" "service" {
  for_each        = keycloak_openid_client.service
  realm_id        = keycloak_realm.realm.id
  client_id       = each.value.id
  default_scopes  = local.default_client_scopes
  optional_scopes = local.optional_client_scopes
}

resource "keycloak_openid_user_realm_role_protocol_mapper" "groups" {
  for_each  = keycloak_openid_client.service
  realm_id  = keycloak_realm.realm.id
  client_id = each.value.id
  name      = "realm-roles-as-groups"

  claim_name          = "groups"
  multivalued         = true
  add_to_id_token     = true
  add_to_access_token = true
  add_to_userinfo     = true
}

resource "keycloak_generic_role_mapper" "service_admins" {
  for_each = toset(["argocd", "grafana", "headlamp", "vault"])

  realm_id  = keycloak_realm.realm.id
  client_id = keycloak_openid_client.service[each.key].id
  role_id   = keycloak_role.admins.id
}

resource "keycloak_openid_client" "additional" {
  count = length(var.additional_clients)

  realm_id  = keycloak_realm.realm.id
  client_id = var.additional_clients[count.index].client_id

  enabled                      = true
  access_type                  = "CONFIDENTIAL"
  standard_flow_enabled        = true
  direct_access_grants_enabled = false
  full_scope_allowed           = false

  root_url            = var.additional_clients[count.index].root_url
  base_url            = "/"
  valid_redirect_uris = var.additional_clients[count.index].redirect_uris
  web_origins         = var.additional_clients[count.index].web_origins
  admin_url           = var.additional_clients[count.index].root_url
}

resource "keycloak_client_scope_assignments" "additional" {
  count           = length(var.additional_clients)
  realm_id        = keycloak_realm.realm.id
  client_id       = keycloak_openid_client.additional[count.index].id
  default_scopes  = local.default_client_scopes
  optional_scopes = local.optional_client_scopes
}

resource "keycloak_openid_user_realm_role_protocol_mapper" "additional_groups" {
  count     = length(var.additional_clients)
  realm_id  = keycloak_realm.realm.id
  client_id = keycloak_openid_client.additional[count.index].id
  name      = "realm-roles-as-groups"

  claim_name          = "groups"
  multivalued         = true
  add_to_id_token     = true
  add_to_access_token = true
  add_to_userinfo     = true
}

resource "keycloak_openid_client" "vaultwarden" {
  realm_id = keycloak_realm.realm.id

  client_id = "vaultwarden"
  name      = "Vaultwarden"

  enabled                      = true
  access_type                  = "CONFIDENTIAL"
  standard_flow_enabled        = true
  direct_access_grants_enabled = false
  full_scope_allowed           = false

  root_url            = "https://vaultwarden.${var.external_domain}"
  base_url            = "/"
  valid_redirect_uris = ["https://vaultwarden.${var.external_domain}/identity/connect/oidc-signin"]
  web_origins         = ["+"]
  admin_url           = "https://vaultwarden.${var.external_domain}"

  access_token_lifespan = "1800"
}

resource "keycloak_client_scope_assignments" "vaultwarden" {
  realm_id        = keycloak_realm.realm.id
  client_id       = keycloak_openid_client.vaultwarden.id
  default_scopes  = local.default_client_scopes
  optional_scopes = local.optional_client_scopes
}

resource "keycloak_openid_user_realm_role_protocol_mapper" "vaultwarden_groups" {
  realm_id  = keycloak_realm.realm.id
  client_id = keycloak_openid_client.vaultwarden.id
  name      = "realm-roles-as-groups"

  claim_name          = "groups"
  multivalued         = true
  add_to_id_token     = true
  add_to_access_token = true
  add_to_userinfo     = true
}

resource "keycloak_saml_client" "veeam" {
  realm_id = keycloak_realm.realm.id

  client_id = "https://vbr.${var.external_domain}/oauth/Saml2"
  name      = "Veeam"
  enabled   = true

  sign_documents            = true
  sign_assertions           = true
  signature_algorithm       = "RSA_SHA256"
  client_signature_required = false
  name_id_format            = "email"
  force_name_id_format      = true
  force_post_binding        = true
  include_authn_statement   = true
  full_scope_allowed        = false

  valid_redirect_uris         = ["https://vbr.${var.external_domain}/oauth/Saml2/Acs"]
  assertion_consumer_post_url = "https://vbr.${var.external_domain}/oauth/Saml2/Acs"
  master_saml_processing_url  = "https://vbr.${var.external_domain}/oauth/Saml2/Acs"
}

resource "keycloak_saml_user_property_protocol_mapper" "veeam_email" {
  realm_id                   = keycloak_realm.realm.id
  client_id                  = keycloak_saml_client.veeam.id
  name                       = "email"
  user_property              = "Email"
  saml_attribute_name        = "email"
  saml_attribute_name_format = "Basic"
}

resource "keycloak_generic_protocol_mapper" "veeam_roles" {
  realm_id        = keycloak_realm.realm.id
  client_id       = keycloak_saml_client.veeam.id
  name            = "role-list"
  protocol        = "saml"
  protocol_mapper = "saml-role-list-mapper"

  config = {
    "attribute.name"       = "http://schemas.xmlsoap.org/claims/Group"
    "attribute.nameformat" = "URI Reference"
    "single"               = "false"
  }
}

resource "keycloak_generic_role_mapper" "veeam_admins" {
  realm_id  = keycloak_realm.realm.id
  client_id = keycloak_saml_client.veeam.id
  role_id   = keycloak_role.admins.id
}
