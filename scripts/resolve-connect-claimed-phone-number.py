"""Find a number claimed by Terraform (connect_phone_numbers) for an external data source.

The number itself is picked by AWS when it is claimed, so it is found by its
country, type and description instead of the E.164 number
(resolve-connect-phone-number.py does that when the number is known).

Query: instance_id, region, country_code, phone_number_type, description.
Result: phone_number_id (Connect UUID) and phone_number (E.164).
"""

import json
import re
import subprocess
import sys


UUID_PATTERN = r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}"


def run_aws(runner, region, *arguments):
    result = runner([
        "aws", "connect", *arguments,
        "--region", region,
        "--output", "json",
        "--no-cli-pager",
    ], text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError(
            "Unable to resolve the claimed Connect phone number: " + result.stderr.strip()
        )
    return json.loads(result.stdout or "{}")


def description_of(runner, region, item):
    # ListPhoneNumbersV2 returns the description; DescribePhoneNumber is the
    # fallback for an AWS CLI that does not.
    if "PhoneNumberDescription" in item:
        return item.get("PhoneNumberDescription") or ""
    details = run_aws(runner, region, "describe-phone-number", "--phone-number-id", item["PhoneNumberId"])
    return details.get("ClaimedPhoneNumberSummary", {}).get("PhoneNumberDescription") or ""


def resolve_claimed_number(query, runner=None):
    instance_id = query["instance_id"]
    region = query["region"]
    country_code = query["country_code"]
    number_type = query["phone_number_type"]
    description = query["description"]

    if not re.fullmatch(UUID_PATTERN, instance_id):
        raise ValueError("instance_id must be an Amazon Connect instance UUID")
    if not re.fullmatch(r"[a-z]{2}(?:-[a-z]+)+-[0-9]+", region):
        raise ValueError("region must be a valid AWS region name")
    if not re.fullmatch(r"[A-Z]{2}", country_code):
        raise ValueError("country_code must be a 2-letter ISO code, e.g. GB")
    if number_type not in ("DID", "TOLL_FREE"):
        raise ValueError("phone_number_type must be DID or TOLL_FREE")
    if not description:
        raise ValueError("description must not be empty")

    runner = runner or subprocess.run
    numbers = run_aws(
        runner, region, "list-phone-numbers-v2",
        "--instance-id", instance_id,
        "--phone-number-country-codes", country_code,
        "--phone-number-types", number_type,
    ).get("ListPhoneNumbersSummaryList", [])

    matches = [
        item for item in numbers
        if item.get("PhoneNumberCountryCode", country_code) == country_code
        and item.get("PhoneNumberType", number_type) == number_type
        and description_of(runner, region, item) == description
    ]
    if len(matches) != 1:
        raise ValueError(
            f"Expected one claimed {country_code} {number_type} number described "
            f"'{description}' in Connect instance {instance_id}; found {len(matches)}. "
            "Apply layer L06d_Phone_Numbers (module connect_phone_numbers) first."
        )

    phone_number_id = matches[0].get("PhoneNumberId", "")
    if not re.fullmatch(UUID_PATTERN, phone_number_id):
        raise ValueError("AWS returned an invalid phone-number resource UUID")

    return {"phone_number_id": phone_number_id, "phone_number": matches[0].get("PhoneNumber", "")}


def main():
    try:
        result = resolve_claimed_number(json.load(sys.stdin))
    except (ValueError, KeyError, RuntimeError, OSError) as error:
        print(str(error), file=sys.stderr)
        return 1
    print(json.dumps(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
