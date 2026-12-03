#============================================================
# Who gets kubectl access: IAM roles -> EKS access entries
#============================================================
#
# Two tiers, both cluster-wide:
#   readonly -> AmazonEKSViewPolicy (no Secrets, no writes)
#   admin    -> AmazonEKSClusterAdminPolicy
#
# Roles come from two places:
#   - plain IAM roles, listed by ARN in var.cluster_*_role_arns
#   - IAM Identity Center permission sets, listed by NAME in
#     var.cluster_*_sso_permission_sets and resolved to a role ARN below
#
# The cluster runs in authentication_mode = "API" (see eks-cluster.tf), so
# these access entries are the only way an IAM principal gets into the
# cluster. There is no aws-auth ConfigMap.

#------------------------------------------------------------
# Identity Center permission set name -> provisioned role ARN
#------------------------------------------------------------
#
# Identity Center provisions each permission set into this account as
#   role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_<name>_<16 hex chars>
# The hex suffix changes if the permission set is ever deleted and recreated,
# so we look the role up by name instead of committing the ARN.
#
# The regex is anchored on both ends so that e.g. "InfraEngineer-Standard"
# cannot match a longer permission set name that starts the same way.
data "aws_iam_roles" "sso_permission_set" {
  for_each = toset(concat(
    var.cluster_readonly_sso_permission_sets,
    var.cluster_admin_sso_permission_sets,
  ))

  name_regex  = "^AWSReservedSSO_${each.key}_[0-9a-f]{16}$"
  path_prefix = "/aws-reserved/sso.amazonaws.com/"

  lifecycle {
    postcondition {
      condition     = length(self.arns) == 1
      error_message = "Expected exactly one IAM role for Identity Center permission set \"${each.key}\", found ${length(self.arns)}. Is the permission set provisioned to this account, and is the name spelled exactly?"
    }
  }
}

locals {
  # Access entry key => principal ARN.
  #
  # Keys must be known at plan time, so plain roles are keyed by their ARN
  # (which also matches how these entries were keyed before, avoiding a
  # destroy/recreate) and Identity Center roles are keyed by permission set
  # name. Access entries take the full role ARN, including the
  # /aws-reserved/sso.amazonaws.com/ path.
  cluster_readonly_principals = merge(
    { for arn in var.cluster_readonly_role_arns : arn => arn },
    { for name in var.cluster_readonly_sso_permission_sets :
      "sso/${name}" => one(data.aws_iam_roles.sso_permission_set[name].arns)
    },
  )

  cluster_admin_principals = merge(
    { for arn in var.cluster_admin_role_arns : arn => arn },
    { for name in var.cluster_admin_sso_permission_sets :
      "sso/${name}" => one(data.aws_iam_roles.sso_permission_set[name].arns)
    },
  )

  cluster_access_entries = merge(
    { for key, arn in local.cluster_readonly_principals : key => {
      principal_arn = arn
      policy_associations = {
        cluster_view = {
          policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy"
          access_scope = { type = "cluster" }
        }
      }
    } },
    { for key, arn in local.cluster_admin_principals : key => {
      principal_arn = arn
      policy_associations = {
        cluster_admin = {
          policy_arn   = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = { type = "cluster" }
        }
      }
    } },
  )
}
