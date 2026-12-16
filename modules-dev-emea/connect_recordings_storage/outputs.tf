output "bucket_name" {
  value = aws_s3_bucket.recordings.id
}

output "kms_key_arn" {
  value = aws_kms_key.recordings.arn
}

output "kms_alias" {
  value = aws_kms_alias.recordings.name
}

output "access_logs_bucket_name" {
  value = aws_s3_bucket.logs.id
}
