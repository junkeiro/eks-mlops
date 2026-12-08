resource "aws_networkfirewall_firewall_policy" "egress" {
  count = var.environment == "prd" ? 1 : 0
  name  = "${local.name_prefix}-nfw-policy"

  firewall_policy {
    stateless_default_actions          = ["aws:forward_to_sfe"]
    stateless_fragment_default_actions = ["aws:forward_to_sfe"]

    stateful_rule_group_reference {
      resource_arn = aws_networkfirewall_rule_group.egress_drop_known_bad[0].arn
    }
  }

  tags = local.merged_tags
}

resource "aws_networkfirewall_rule_group" "egress_drop_known_bad" {
  count    = var.environment == "prd" ? 1 : 0
  capacity = 100
  name     = "${local.name_prefix}-nfw-rg"
  type     = "STATEFUL"

  rule_group {
    rules_source {
      rules_source_list {
        generated_rules_type = "DENYLIST"
        target_types         = ["HTTP_HOST", "TLS_SNI"]
        targets              = ["malware.example.com"]
      }
    }
  }

  tags = local.merged_tags
}

resource "aws_networkfirewall_firewall" "per_az" {
  count               = var.environment == "prd" ? var.az_count : 0
  name                = "${local.name_prefix}-nfw-${count.index}"
  firewall_policy_arn = aws_networkfirewall_firewall_policy.egress[0].arn
  vpc_id              = aws_vpc.mexico.id

  subnet_mapping {
    subnet_id = aws_subnet.firewall[count.index].id
  }

  tags = local.merged_tags
}