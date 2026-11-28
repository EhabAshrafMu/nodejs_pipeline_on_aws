# 🚀 Node.js CI/CD Pipeline on AWS using Terraform, Ansible, Jenkins, and Docker 🚀
This project is for learning purposes only.

This project sets up a complete CI/CD pipeline for a Node.js application on AWS. Terraform provisions a private network and servers, Ansible configures the app server, and Jenkins builds and deploys the app as a Docker container. The app server has no public IP: everything reaches it through a bastion host.

## 📁 Project Structure

```bash
.
├── infrstructure_using_terraform
│   ├── amidata.tf              # Looks up the latest official Ubuntu 22.04 AMI
│   ├── backend.tf              # Encrypted S3 remote state with native locking
│   ├── compute_resources.tf    # Bastion (public subnet) and app server (private subnet)
│   ├── environments
│   │   └── dev.tfvars          # Non-secret dev settings used by the pipeline
│   ├── Jenkinsfile             # Infrastructure pipeline (plan, approve, apply)
│   ├── main.tf                 # Provider and network module
│   ├── network                 # Reusable module: VPC, subnets, IGW, NAT, route tables
│   │   ├── internetgw.tf
│   │   ├── natgateway.tf
│   │   ├── output.tf
│   │   ├── routetables.tf
│   │   ├── subnets.tf
│   │   ├── variables.tf
│   │   └── vpc.tf
│   ├── output.tf
│   ├── README.md
│   ├── secrets.tf              # Generates the SSH key and stores it in SSM Parameter Store
│   ├── securitygroups.tf
│   ├── variables.tf
│   └── versions.tf             # Terraform and provider version pins
├── Jenkinsfile                 # Application deployment pipeline
└── simple_nodejs_application
    ├── ansible.cfg
    ├── deploy_node_app.yml     # Installs Docker and Git on the app server
    ├── Dockerfile
    ├── host_vars
    │   └── app_node.yml        # Connection details for the app server
    ├── inventory
    └── nodeapp
        ├── app.js
        └── package.json
```

## Architecture

```
┌─────────────┐     ┌──────────────┐     ┌───────────────────┐
│             │     │              │     │                   │
│   Jenkins   ├────►│  Bastion     ├────►│  Private EC2      │
│   Server    │ SSH │  Host        │ SSH │  Instance         │
│             │     │  (Public IP) │     │  (Private IP)     │
└─────────────┘     └──────────────┘     └─────────┬─────────┘
                    public subnet        private   │ outbound only
                                         subnet    ▼ via NAT Gateway
                                         ┌───────────────────┐
                                         │  Docker container │
                                         │  (Node.js app)    │
                                         └───────────────────┘
```

- **Network:** a VPC with a public subnet (route to the Internet Gateway) and a private subnet (route to a NAT Gateway). The app server can download packages but can't be reached from the internet.
- **Access:** the app server's security group accepts SSH **only from the bastion's security group**. Port 3000 is open only inside the VPC.
- **Keys:** Terraform generates a 4096-bit SSH key pair and stores the private key in SSM Parameter Store as a SecureString.
- **Jump, don't copy:** Jenkins and Ansible tunnel through the bastion (ProxyJump / ProxyCommand). No code or keys are stored on the bastion.

## Setup Instructions

### Step 1: Set up AWS infrastructure with Terraform

1. Clone the repository and go to `infrstructure_using_terraform`.
2. Review `environments/dev.tfvars`. Set `allowed_ssh_cidr` to your own IP (`x.x.x.x/32`).
3. Initialize Terraform (requires Terraform 1.10+), then commit the generated `.terraform.lock.hcl`:
   ```bash
   terraform init
   ```
4. Plan and apply:
   ```bash
   terraform plan -var-file=environments/dev.tfvars -out=tfplan
   terraform apply tfplan
   ```
5. Get the IPs and the private key:
   ```bash
   terraform output bastion_public_ip
   terraform output application_private_ip
   terraform output -raw ssh_key_instructions   # prints the command to fetch the key from SSM
   ```

Or run it through Jenkins with `infrstructure_using_terraform/Jenkinsfile`: init, format check, validate, saved plan, **manual approval**, apply that exact plan, then trigger the deploy job with the new IPs.

### Step 2: Configure the app server with Ansible

1. Fill in `simple_nodejs_application/host_vars/app_node.yml` with the IPs and the path to the private key. For anything real, encrypt it with `ansible-vault encrypt`.
2. From `simple_nodejs_application`, run:
   ```bash
   ansible-playbook deploy_node_app.yml
   ```

### Step 3: Set up the Jenkins deployment pipeline

Required plugins: Git, SSH Agent, Credentials, Pipeline, Workspace Cleanup.

1. **Credentials:** add an "SSH Username with private key" credential with ID `ssh-to-access-the-private-ec2` (user `ubuntu`, the key from SSM). The same key works for the bastion and the app server.
2. **Variables:** set `APP_NAME` and `GIT_REPO` (this repo, or any repo with the same `simple_nodejs_application/` layout) as global or job variables. `EC2_PRIVATE_IP` and `BASTION_HOST_IP` are job parameters that the infra pipeline passes in. You can also set them as global variables.
3. Create a pipeline job named `deploy-nodejs-app` that uses the root `Jenkinsfile`.

## How the deployment pipeline works

1. **Check Inputs:** fails early if the IPs are missing.
2. **Clone Repository:** clean workspace, clone `GIT_REPO`.
3. **Trust Bastion Host Key:** adds the bastion's key to `known_hosts`. Options on the ssh command line don't apply to `-J` jump hosts, so this has to happen first.
4. **Deploy:** through the bastion with ProxyJump, copies only the `Dockerfile` and `nodeapp/` to the app server, builds an image tagged with the build number, replaces the running container, and keeps the 3 newest images for rollback.
5. **Verify:** curls the app on the server until it returns HTTP 200 (up to ~30 seconds). If it doesn't, the build fails and prints the container logs.

### Rolling back

The last 3 builds are kept on the app server. To go back to a previous build:
```bash
docker images <APP_NAME>          # see available build numbers
docker rm -f <APP_NAME>
docker run -d --name <APP_NAME> -p 3000:3000 --restart unless-stopped <APP_NAME>:<previous build>
```

## Security Considerations

- The private server has no public IP and only accepts SSH from the bastion's security group.
- The SSH key lives in SSM Parameter Store and in Jenkins credentials. It is never stored on the bastion.
- Host keys use `StrictHostKeyChecking=accept-new`: a host is trusted on first connection, and the connection is refused if its key later changes.
- Terraform state is stored encrypted in S3 with locking. **Note:** the generated private key is also written to Terraform state, which is why the pipeline never archives state or plan files.
- The container runs as a non-root user.

## Known limitations and next steps

These are deliberate simplifications for a learning project, and what I'd change for production:

- **Replace the bastion with SSM Session Manager:** no open port 22, no SSH keys, IAM-controlled and logged access.
- **Zero-downtime deploys:** the container is stopped before the new one starts. An ALB with two targets (or blue/green) would avoid the gap and also make the app publicly reachable.
- **Build once, deploy many:** build the image in CI and push it to ECR, so the server only pulls and runs it.
- **No long-lived AWS keys:** run Jenkins on EC2 with an IAM instance profile instead of access keys in Jenkins credentials.
- **Don't generate the key in Terraform:** create it outside Terraform (or drop SSH with Session Manager) so it never lands in state.
- **High availability:** one NAT Gateway and one app server in a single AZ each.

## Troubleshooting

1. **SSH connection failures**
   - Check that the Jenkins credential holds the right key and the user is `ubuntu`.
   - Check that `allowed_ssh_cidr` includes the Jenkins server's public IP.
   - `Host key verification failed` after recreating a server with the same IP: remove the old entry with `ssh-keygen -R <ip>`.
2. **Docker build failures**
   - Make sure the Ansible playbook has run, so Docker is installed and `ubuntu` is in the `docker` group.
3. **Verify stage fails**
   - The pipeline prints the last 50 log lines. On the server: `docker logs <APP_NAME>`.
   - Check that nothing else is using port 3000.

## Contributing

Please reach out to me if you have any advice. This is for learning purposes only.
