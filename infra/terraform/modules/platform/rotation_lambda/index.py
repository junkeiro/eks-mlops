def handler(event, context):
    # Status-only logging; never log SecretString (see CloudWatch data protection policy).
    print("rotation_status=not_implemented_stub")
    return {"statusCode": 200}