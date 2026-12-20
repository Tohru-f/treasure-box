data "aws_ssm_parameter" "secret_key_base" {
  name            = "/treasure-box/production/backend/secret-key-base"
  with_decryption = "true"
}