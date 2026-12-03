variable "aws_region" {
  description = "Region AWS de la practica"
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "Nombre del cluster EKS (debe ser unico en la cuenta)"
  type        = string
  default     = "andes-eks-ormeno"
}

variable "kubernetes_version" {
  description = "Version de Kubernetes soportada por EKS"
  type        = string
  default     = "1.37"
}

variable "vpc_cidr" {
  description = "CIDR de la VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR de las 2 subredes publicas"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR de las 2 subredes privadas"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "cluster_role_name" {
  description = "Rol IAM precreado por el laboratorio para el plano de control EKS"
  type        = string
  default     = "c242994a6083299l18868294t1w730335-LabEksClusterRole-D7Rmu0oRqB3a"
}

variable "node_role_name" {
  description = "Rol IAM con instance profile y permisos CNI/EBS/ELB para los nodos"
  type        = string
  default     = "LabRole"
}

variable "node_instance_type" {
  description = "Tipo de instancia permitido por la practica"
  type        = string
  default     = "t3.small"
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_min_size" {
  type    = number
  default = 1
}

variable "node_max_size" {
  type    = number
  default = 3
}

variable "project" {
  type    = string
  default = "andes-market-ap7"
}

variable "owner" {
  type    = string
  default = "Gregori Mitchel Ormeno Sanchez"
}
