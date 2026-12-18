import importlib.util
import json
from pathlib import Path
import subprocess
import unittest
from unittest import mock


SCRIPT = Path(__file__).resolve().parents[1] / "resolve-connect-claimed-phone-number.py"
SPEC = importlib.util.spec_from_file_location("resolve_connect_claimed_phone_number", SCRIPT)
RESOLVER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(RESOLVER)

INSTANCE_ID = "11111111-2222-4333-8444-555555555555"
UK_ID = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
OTHER_ID = "ffffffff-bbbb-4ccc-8ddd-eeeeeeeeeeee"
QUERY = {
    "instance_id": INSTANCE_ID,
    "region": "eu-central-1",
    "country_code": "GB",
    "phone_number_type": "DID",
    "description": "BTSGSD-DEV-EMEA UK",
}


def completed(payload):
    return subprocess.CompletedProcess([], 0, stdout=json.dumps(payload), stderr="")


def listing(numbers):
    return completed({"ListPhoneNumbersSummaryList": numbers})


def number(number_id, description, phone="+442071234567", country="GB", kind="DID"):
    return {
        "PhoneNumberId": number_id, "PhoneNumber": phone,
        "PhoneNumberCountryCode": country, "PhoneNumberType": kind,
        "PhoneNumberDescription": description,
    }


class ResolveClaimedPhoneNumberTests(unittest.TestCase):
    def test_returns_the_number_with_the_description_and_filters_the_listing(self):
        runner = mock.Mock(return_value=listing([
            number(OTHER_ID, "someone else's number", phone="+442079999999"),
            number(UK_ID, QUERY["description"]),
        ]))
        self.assertEqual(
            RESOLVER.resolve_claimed_number(QUERY, runner=runner),
            {"phone_number_id": UK_ID, "phone_number": "+442071234567"},
        )
        command = runner.call_args.args[0]
        self.assertEqual(command[:3], ["aws", "connect", "list-phone-numbers-v2"])
        self.assertEqual(command[command.index("--instance-id") + 1], INSTANCE_ID)
        self.assertEqual(command[command.index("--phone-number-country-codes") + 1], "GB")
        self.assertEqual(command[command.index("--phone-number-types") + 1], "DID")
        self.assertEqual(command[command.index("--region") + 1], "eu-central-1")

    def test_falls_back_to_describe_when_the_listing_has_no_description(self):
        listed = number(UK_ID, None)
        del listed["PhoneNumberDescription"]
        runner = mock.Mock(side_effect=[
            listing([listed]),
            completed({"ClaimedPhoneNumberSummary": {"PhoneNumberDescription": QUERY["description"]}}),
        ])
        self.assertEqual(RESOLVER.resolve_claimed_number(QUERY, runner=runner)["phone_number_id"], UK_ID)
        describe = runner.call_args_list[1].args[0]
        self.assertEqual(describe[:3], ["aws", "connect", "describe-phone-number"])
        self.assertEqual(describe[describe.index("--phone-number-id") + 1], UK_ID)

    def test_missing_or_ambiguous_number_fails_instead_of_picking_one(self):
        match = number(UK_ID, QUERY["description"])
        for numbers in [[], [number(OTHER_ID, "other")], [match, dict(match, PhoneNumberId=OTHER_ID)]]:
            with self.subTest(count=len(numbers)):
                with self.assertRaisesRegex(ValueError, "Apply layer L06d_Phone_Numbers"):
                    RESOLVER.resolve_claimed_number(QUERY, runner=mock.Mock(return_value=listing(numbers)))

    def test_invalid_inputs_do_not_call_aws(self):
        for key, value in [
            ("instance_id", "not-a-uuid"),
            ("region", "Frankfurt"),
            ("country_code", "gb"),
            ("phone_number_type", "MOBILE"),
            ("description", ""),
        ]:
            with self.subTest(key=key):
                runner = mock.Mock()
                with self.assertRaises(ValueError):
                    RESOLVER.resolve_claimed_number(dict(QUERY, **{key: value}), runner=runner)
                runner.assert_not_called()

    def test_aws_error_is_reported(self):
        runner = mock.Mock(return_value=subprocess.CompletedProcess([], 255, stdout="", stderr="AccessDenied"))
        with self.assertRaisesRegex(RuntimeError, "AccessDenied"):
            RESOLVER.resolve_claimed_number(QUERY, runner=runner)


if __name__ == "__main__":
    unittest.main()
