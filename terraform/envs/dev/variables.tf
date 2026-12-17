variable "region" {
  description = "The only region the SCP allows."
  type        = string
  default     = "us-east-1"
}


variable "enable_interface_endpoints" {
  description = "Interface VPC endpoints cost ~$0.01/hour each. Set to false when you're not working to stop paying for them."
  type        = bool
  default     = true
}

variable "app_image_tag" {
  description = "Which image version to run. Jenkins will set this to the git commit SHA in Phase 4."
  type        = string
  default     = "d12afba7539d"
}

variable "app_desired_count" {
  description = "How many copies of the app to run. 2 = one per AZ. Set to 0 when you're not working to stop paying for tasks."
  type        = number
  default     = 2
}
