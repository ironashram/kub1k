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
