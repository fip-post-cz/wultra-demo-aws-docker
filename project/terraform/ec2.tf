variable "instance_name" {
  type     = string
  nullable = false
}

variable "instance_type" {
  type     = string
  default  = "t3a.large"
  nullable = false
}

variable "root_volume_size" {
  description = "Root volume size in GiB."
  type        = number
  default     = 20
  nullable    = false
}

variable "ssh_public_key" {
  description = "SSH public key for the \"admin\" user, e.g. ssh-ed25519 AAAA..."
  type        = string
  nullable    = false
}

variable "ssh_allowed_cidrs" {
  description = "IPv4 CIDRs allowed to connect over SSH, e.g. [\"203.0.113.10/32\"]. Empty list allows access from everywhere."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for cidr in var.ssh_allowed_cidrs : can(cidrnetmask(cidr))])
    error_message = "Use IPv4 CIDRs with a mask, e.g. \"203.0.113.10/32\"."
  }
}

variable "app_allowed_cidrs" {
  description = "IPv4 CIDRs allowed to connect to the PowerAuth test server on port 8080, e.g. [\"203.0.113.10/32\"]. Empty list allows access from everywhere."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for cidr in var.app_allowed_cidrs : can(cidrnetmask(cidr))])
    error_message = "Use IPv4 CIDRs with a mask, e.g. \"203.0.113.10/32\"."
  }
}

variable "github_repository" {
  description = "Public GitHub repository with the releases, OWNER/NAME."
  type        = string
  nullable    = false
}

variable "release_version" {
  description = "Git tag of the release to install, e.g. v1.0.0. A change replaces the instance."
  type        = string
  nullable    = false
}

variable "cloud_init_path" {
  description = "Path to the cloud-init user data template, relative to the project directory (where variables.tfvars is). Null disables it."
  type        = string
  default     = null
}


# Official Debian 13 (trixie) image, https://wiki.debian.org/Cloud/AmazonEC2Image/Trixie

data "aws_ami" "debian_trixie" {
  most_recent = true
  owners      = ["136693071363"]

  filter {
    name   = "name"
    values = ["debian-13-amd64-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}


# Security Group

resource "aws_security_group" "instance" {
  name        = var.instance_name
  description = "EC2 instance"
  vpc_id      = aws_vpc.this.id

  tags = {
    Name = var.instance_name
  }
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  for_each = toset(length(var.ssh_allowed_cidrs) > 0 ? var.ssh_allowed_cidrs : ["0.0.0.0/0"])

  security_group_id = aws_security_group.instance.id

  ip_protocol = "tcp"
  from_port   = 22
  to_port     = 22
  cidr_ipv4   = each.key
}

resource "aws_vpc_security_group_ingress_rule" "app" {
  for_each = toset(length(var.app_allowed_cidrs) > 0 ? var.app_allowed_cidrs : ["0.0.0.0/0"])

  security_group_id = aws_security_group.instance.id

  ip_protocol = "tcp"
  from_port   = 8080
  to_port     = 8080
  cidr_ipv4   = each.key
}

resource "aws_vpc_security_group_egress_rule" "ipv4" {
  security_group_id = aws_security_group.instance.id

  ip_protocol = "-1"
  cidr_ipv4   = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "ipv6" {
  security_group_id = aws_security_group.instance.id

  ip_protocol = "-1"
  cidr_ipv6   = "::/0"
}


# EC2 Instance

resource "aws_key_pair" "this" {
  key_name   = var.instance_name
  public_key = var.ssh_public_key
}

resource "aws_instance" "this" {
  ami                    = data.aws_ami.debian_trixie.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public[0].id
  vpc_security_group_ids = [aws_security_group.instance.id]
  key_name               = aws_key_pair.this.key_name
  ipv6_address_count     = 1

  # Runs only on the first boot, so a change replaces the instance
  user_data_replace_on_change = true
  user_data = var.cloud_init_path == null ? null : templatefile("${path.module}/../${var.cloud_init_path}", {
    release_url = "https://github.com/${var.github_repository}/releases/download/${var.release_version}/powerauth.tgz"
  })

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_size
    encrypted   = true
  }

  tags = {
    Name = var.instance_name
  }

  # A newly released AMI must not replace the running instance
  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [
    aws_route.public_ipv4,
    aws_route_table_association.public
  ]
}

resource "aws_eip" "this" {
  domain   = "vpc"
  instance = aws_instance.this.id

  tags = {
    Name = var.instance_name
  }

  depends_on = [aws_internet_gateway.this]
}

output "instance" {
  value = {
    id        = aws_instance.this.id
    public_ip = aws_eip.this.public_ip
    ssh       = "ssh admin@${aws_eip.this.public_ip}"
    app       = "http://${aws_eip.this.public_ip}:8080/powerauth-test-server/"
  }
}
