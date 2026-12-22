
# Testing environment in AWS

Terraform creates a VPC with three public subnets (one per availability zone) and
one EC2 instance (t3a.large, Debian 13 trixie) in the first subnet.

All scripts require credentials to the AWS environment:

```
export AWS_ACCESS_KEY_ID=''
export AWS_SECRET_ACCESS_KEY=''
export AWS_DEFAULT_REGION=''
```

## Create and destroy

wultra_apply.sh and wultra_destroy.sh

Settings are in the variables.tfvars file:

- ssh_allowed_cidrs - IPv4 ranges allowed to connect over SSH, empty list allows everyone
- app_allowed_cidrs - the same for the PowerAuth test server on port 8080

wultra_apply.sh then waits up to 300 seconds until SSH connects, `cloud-init status` is done and `docker info` works on the instance.
It exits with an error when the instance is not ready in time.

Then it checks the test server from outside and prints its addresses.

## Release

The content of the release directory is installed on the instance from a GitHub release:

1. A pushed git tag starts .github/workflows/release.yaml, which packs the directory into powerauth.tgz and creates the release. It also builds the image from Dockerfile and pushes it to ghcr.io.
2. Set the tag as release_version in variables.tfvars and as the image tag in the root docker-compose.yaml, and run wultra_apply.sh. A change of the version replaces the instance including its data.
3. Cloud-init (debian/cloud-init.sh) downloads powerauth.tgz to /opt/powerauth and runs install.sh, which installs Docker and starts the stack.

```
git tag v1.0.0
git push origin v1.0.0
```

The repository must be public, cloud-init downloads the release without a login.
Cloud-init runs as root on the first boot only. Its log is in /var/log/cloud-init-output.log on the instance.

## SSH key

wultra_apply.sh generates the key pair data/id_ed25519 when it does not exist, otherwise it uses the existing one.
Keep it, a new key is not added to an already running instance.

## Connect

The public IP address is in the `instance` output:

```
ssh -i ./data/id_ed25519 admin@<public_ip>
```

It is an Elastic IP, so it stays the same when the instance is stopped and started.

## PowerAuth

release/docker-compose.yaml runs the PowerAuth test server with everything it needs: PostgreSQL, PowerAuth server and enrollment server.

On the instance the test server is at http://<public_ip>:8080/powerauth-test-server/.
Its API has no authentication and uses plain HTTP, so use it for a demo only. The other services are not reachable from outside.

Create an activation on the instance:

```
sudo /opt/powerauth/powerauth_activate.sh
```

Run the stack locally from the release directory:

```
cp .env.template .env    # fill in the empty required values
docker compose up -d --wait
./powerauth_activate.sh
```

powerauth_activate.sh [APPLICATION_ID] [USER_ID] [PIN] creates an application and an active activation. Every run creates a new activation.

Locally the test server is at http://localhost:8080/powerauth-test-server/.
