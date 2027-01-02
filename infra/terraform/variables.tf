# Runner VM inputs. create-runner.sh fills these from the host it
# runs on (CPU threads, free RAM, storage pools); the validations
# below hold the build floors when terraform is run directly.
# github_token arrives via TF_VAR_github_token env only, never a file.

variable "name" {
  description = "VM name; also the hostname, the volume prefix, the GitHub runner name and the terraform workspace. Each runner VM needs its own."
  type        = string
  default     = "iso-builder-prod"

  validation {
    # Short enough that the runner's systemd unit name
    # (actions.runner.fa-saikat-shopno-os.<name>.service) stays whole.
    condition     = can(regex("^[a-z][a-z0-9-]{1,29}$", var.name))
    error_message = "name: 2-30 chars, lowercase letters, digits and dashes, starting with a letter."
  }
}

variable "runner_labels" {
  description = "GitHub runner labels. Production carries iso-builder (what build-iso.yml targets); a canary must not, or it takes production jobs."
  type        = list(string)
  default     = ["self-hosted", "linux", "iso-builder", "kvm"]

  validation {
    condition     = contains(var.runner_labels, "self-hosted") && alltrue([for l in var.runner_labels : can(regex("^[A-Za-z0-9._-]+$", l))])
    error_message = "runner_labels: must include self-hosted; labels are letters, digits, dot, dash, underscore."
  }
}

variable "github_token" {
  description = "Runner registration token (1 h expiry). TF_VAR_github_token env only."
  type        = string
  sensitive   = true
  default     = ""
}

variable "vcpu" {
  description = "vCPUs. Keep at or below the host's thread count (create-runner.sh enforces it; terraform cannot see the host)."
  type        = number
  default     = 4

  validation {
    condition     = var.vcpu >= 2 && floor(var.vcpu) == var.vcpu
    error_message = "vcpu: a whole number, at least 2."
  }
}

variable "memory_gib" {
  description = "RAM in GiB. 8 is the floor: 4 GiB starved the /tmp tmpfs and the squashfs step."
  type        = number
  default     = 8

  validation {
    condition     = var.memory_gib >= 8 && floor(var.memory_gib) == var.memory_gib
    error_message = "memory_gib: a whole number, at least 8 (the build's floor)."
  }
}

variable "disk_gib" {
  description = "Boot disk in GiB (thin qcow2). A desktop build plus the persistent runner workspace needs about 60."
  type        = number
  default     = 60

  validation {
    condition     = var.disk_gib >= 60 && floor(var.disk_gib) == var.disk_gib
    error_message = "disk_gib: a whole number, at least 60."
  }
}

variable "storage_pool" {
  description = "libvirt storage pool for the VM's disks. No default: pools differ per host (virsh pool-list)."
  type        = string
}

variable "network_name" {
  description = "Existing libvirt network to attach to. Not managed here (network.xml, created by create-runner.sh), so destroying one runner never takes the network from another."
  type        = string
  default     = "shopno-runner"
}

variable "image_url" {
  description = "Stock Debian trixie cloud image."
  type        = string
  default     = "https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-amd64.qcow2"
}
