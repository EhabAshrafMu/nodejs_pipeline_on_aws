# Non-secret settings for the dev environment, used by the infra Jenkins pipeline
region              = "eu-north-1"
vpc_cidr            = "10.0.0.0/16"
public_subnet_cidr  = "10.0.1.0/24"
private_subnet_cidr = "10.0.2.0/24"
instance_type       = "t3.micro"
project_tag         = "nodejs-pipeline"

# Replace with your office or Jenkins public IP, e.g. "203.0.113.10/32"
allowed_ssh_cidr = "0.0.0.0/0"
