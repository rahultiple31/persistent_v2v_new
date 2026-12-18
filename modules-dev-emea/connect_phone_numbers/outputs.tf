output "phone_numbers" {
  description = "Claimed numbers by key: E.164 number, ID, ARN and claim status."
  value = {
    for key, number in aws_connect_phone_number.this : key => {
      phone_number = number.phone_number
      id           = number.id
      arn          = number.arn
      country_code = number.country_code
      type         = number.type
      status       = try(number.status[0].status, null)
    }
  }
}
