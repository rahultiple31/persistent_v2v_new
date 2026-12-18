terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.21.0, < 7.0.0"
    }
  }
}

variable "instance_arn" {
  description = "Target Amazon Connect instance ARN."
  type        = string
}

variable "name" {
  description = "Amazon Connect data table name."
  type        = string
}

variable "stack_name" {
  description = "CloudFormation stack name."
  type        = string
}

variable "logical_id" {
  description = "CloudFormation logical ID for the data table."
  type        = string
}

variable "description" {
  description = "Description of the data table and its CloudFormation stack."
  type        = string
}

variable "csv_content" {
  description = "CSV header and production data records."
  type        = string
}

variable "primary_columns" {
  description = "Columns that form the Connect data table primary key."
  type        = list(string)
}

variable "phone_columns" {
  description = "Phone columns whose spreadsheet formatting is normalized."
  type        = set(string)
}

variable "tags" {
  description = "Common production resource tags."
  type        = map(string)
}

locals {
  csv_rows = csvdecode(trimspace(trimprefix(var.csv_content, "\uFEFF")))
  columns  = try(keys(local.csv_rows[0]), [])

  rows = [
    for row in local.csv_rows : {
      for column, value in row : column => (
        contains(var.phone_columns, column)
        ? trimprefix(trimspace(value), "'")
        : value
      )
    }
  ]

  attribute_ids = {
    for column in local.columns : column => "Attribute${replace(column, "_", "")}"
  }

  record_ids = [
    for row in local.rows : (
      length(var.primary_columns) == 1
      ? trimprefix(row[var.primary_columns[0]], "+")
      : md5(jsonencode([for column in var.primary_columns : row[column]]))
    )
  ]

  template = {
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = var.description
    Parameters               = { InstanceArn = { Type = "String" } }

    Resources = merge(
      {
        (var.logical_id) = {
          Type = "AWS::Connect::DataTable"
          Properties = {
            InstanceArn    = { Ref = "InstanceArn" }
            Name           = var.name
            Description    = var.description
            Status         = "PUBLISHED"
            TimeZone       = "UTC"
            ValueLockLevel = "NONE"
            Tags = [
              for key, value in merge(var.tags, { Name = var.name }) :
              { Key = key, Value = value }
            ]
          }
        }
      },
      {
        for column in local.columns : local.attribute_ids[column] => {
          Type = "AWS::Connect::DataTableAttribute"
          Properties = {
            InstanceArn  = { Ref = "InstanceArn" }
            DataTableArn = { "Fn::GetAtt" = [var.logical_id, "Arn"] }
            Name         = column
            ValueType    = "TEXT"
            Primary      = contains(var.primary_columns, column)
          }
        }
      },
      {
        for index, row in local.rows : "Record${local.record_ids[index]}" => {
          Type = "AWS::Connect::DataTableRecord"
          # Chained so CloudFormation updates the records one at a time. In
          # parallel, Connect fails them with "Concurrency conflict while
          # updating Attribute" (apply run 5981886, 2026-12-10). The first
          # record waits for the table, each other one for the record before it.
          DependsOn = [
            index == 0 ? var.logical_id : "Record${local.record_ids[index - 1]}"
          ]
          Properties = {
            InstanceArn  = { Ref = "InstanceArn" }
            DataTableArn = { "Fn::GetAtt" = [var.logical_id, "Arn"] }
            DataTableRecord = {
              PrimaryValues = [
                for column in var.primary_columns : {
                  AttributeId    = { "Fn::GetAtt" = [local.attribute_ids[column], "AttributeId"] }
                  AttributeValue = row[column]
                }
              ]
              Values = [
                for column in local.columns : {
                  AttributeId    = { "Fn::GetAtt" = [local.attribute_ids[column], "AttributeId"] }
                  AttributeValue = row[column]
                } if !contains(var.primary_columns, column)
              ]
            }
          }
        }
      }
    )

    Outputs = {
      DataTableArn = { Value = { "Fn::GetAtt" = [var.logical_id, "Arn"] } }
    }
  }
}

resource "aws_cloudformation_stack" "this" {
  name          = var.stack_name
  template_body = jsonencode(local.template)
  parameters    = { InstanceArn = var.instance_arn }
  tags          = var.tags

  # Data table stacks take about 30 minutes in eu-central-1 (records are
  # created one at a time); the 30-minute default timed out on 2026-12-18.
  # Stays under the 180-minute apply job timeout.
  timeouts {
    create = "100m"
    update = "100m"
    delete = "60m"
  }

  lifecycle {
    precondition {
      condition     = length(local.rows) > 0
      error_message = "Supply a header and at least one data row for the Connect data table."
    }

    precondition {
      condition = length(var.primary_columns) > 1 || alltrue([
        for row in local.rows : can(regex("^\\+[1-9][0-9]{1,14}$", row.system_phonenumber))
      ])
      error_message = "Single-key phone tables require E.164 system_phonenumber values."
    }
  }
}

output "id" {
  description = "ID of the created Connect data table."
  value       = element(reverse(split("/", aws_cloudformation_stack.this.outputs["DataTableArn"])), 0)
}
