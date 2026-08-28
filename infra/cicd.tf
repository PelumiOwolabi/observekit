# Lets GitHub Actions assume an AWS role via OIDC federation instead of
# storing long-lived AWS access keys as a repo secret.
data "tls_certificate" "github_actions" {
  url = "https://token.actions.githubusercontent.com/.well-known/openid-configuration"
}

resource "aws_iam_openid_connect_provider" "github_actions" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.github_actions.certificates[0].sha1_fingerprint]
}

# Scoped to this exact repo's main branch only - a workflow run from a fork
# or a feature branch cannot assume this role.
locals {
  github_owner = split("/", var.github_repo)[0]
  github_name  = split("/", var.github_repo)[1]
}

data "aws_iam_policy_document" "github_actions_assume_role" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github_actions.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # GitHub's sub claim comes in two forms depending on account settings:
    # classic "repo:OWNER/NAME:ref:..." and the newer immutable-ID form
    # "repo:OWNER@ownerId/NAME@repoId:ref:...". The wildcard sits right
    # after a literal "@" so it can only extend an exact owner/repo match
    # (e.g. "PelumiOwolabi@*") - it can't be satisfied by a different
    # account whose name merely starts with the same prefix.
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${local.github_owner}/${local.github_name}:ref:refs/heads/main",
        "repo:${local.github_owner}@*/${local.github_name}@*:ref:refs/heads/main",
      ]
    }
  }
}

resource "aws_iam_role" "github_actions_deploy" {
  name               = "${var.project_name}-github-actions-deploy"
  assume_role_policy = data.aws_iam_policy_document.github_actions_assume_role.json
}

# Deploys run over SSM (aws ssm send-command), not SSH: no key pair to
# manage and no need to open port 22 to GitHub-hosted runners, which have
# no fixed IP range to restrict it to.
data "aws_iam_policy_document" "github_actions_deploy" {
  statement {
    actions = ["ssm:SendCommand"]
    resources = [
      aws_instance.flask_app.arn,
      "arn:aws:ssm:${var.aws_region}::document/AWS-RunShellScript",
    ]
  }

  statement {
    actions = [
      "ssm:GetCommandInvocation",
      "ssm:ListCommandInvocations",
    ]
    # These SSM read APIs don't support resource-level restriction.
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "github_actions_deploy" {
  name   = "${var.project_name}-github-actions-deploy"
  role   = aws_iam_role.github_actions_deploy.id
  policy = data.aws_iam_policy_document.github_actions_deploy.json
}
