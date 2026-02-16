#!/bin/bash
set -e # Stops the script if any command fails

aws --endpoint-url=http://localhost:4566 cloudformation delete-stack \
    --stack-name Patient-Management

aws --endpoint-url=http://localhost:4566 cloudformation deploy \
    --stack-name Patient-Management \
    --template-file "./cdk.out/localStack.template.json"

aws --endpoint-url=http://localhost:4566 elbv2 describe-load-balancers \
    --query "LoadBalancers[0].DNSName" --output text