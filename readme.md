# PowerAuth demo in AWS

Creates one EC2 instance in AWS and runs the PowerAuth test server on it. Terraform and the other tools are in a ready-made Docker image, so only Git and Docker with Docker Compose are needed.

The test server is public, without authentication and over plain HTTP. Use it for a demo only.

## Settings

1. Download the project:

   ```
   git clone https://github.com/fip-post-cz/wultra-demo-aws-docker.git
   cd wultra-demo-aws-docker
   ```

2. Copy `.env.template` to `.env` and fill in the AWS credentials:

   ```
   AWS_ACCESS_KEY_ID=''
   AWS_SECRET_ACCESS_KEY=''
   AWS_DEFAULT_REGION=''
   ```

3. Check `project/variables.tfvars`: the region, the IP addresses allowed to connect and `release_version`, the version to install.

## Create

```
docker compose run --rm --env-from-file .env wultra-demo wultra_apply.sh
```

Terraform shows the plan and waits for `yes`. The script then waits until the instance is ready and prints the addresses to open in a browser.

A change of `release_version` replaces the instance including its data.

## Destroy

```
docker compose run --rm --env-from-file .env wultra-demo wultra_destroy.sh
```

Removes everything the first command created in AWS. It also waits for `yes`.

## Data

The `data` directory holds the Terraform state and the SSH key. Do not delete it while the instance exists, Terraform would lose track of it.

```
ssh -i ./data/id_ed25519 admin@<public_ip>
```
