vpc_name      = "abc"
instance_name = "wultra-demo"
cidr          = "10.237.0.0/20"
region        = "us-west-2"

cloud_init_path = "./debian/cloud-init.sh"

# Release installed by cloud-init, a change of the version replaces the instance
github_repository = "fip-post-cz/wultra-demo-aws-docker"
release_version   = "v1.0.0"

# ssh_public_key is set by wultra_apply.sh

# Empty list allows SSH from everywhere, e.g. ["203.0.113.10/32"] restricts it
ssh_allowed_cidrs = []

# The same for the PowerAuth test server on port 8080
app_allowed_cidrs = []
