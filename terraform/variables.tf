variable "project_id" {
  description = "ID do projeto GCP."
  type        = string
}

variable "region" {
  description = "Região do GCP (São Paulo, por latência com o Brasil)."
  type        = string
  default     = "southamerica-east1"
}

variable "zone" {
  description = "Zona do cluster zonal. Zonal custa menos e basta para um ambiente de teste."
  type        = string
  default     = "southamerica-east1-c" # a zona b ficou sem capacidade (GCE_STOCKOUT) no teste; ver docs/DIARIO.md
}

variable "cluster_name" {
  type    = string
  default = "f2m-gke"
}

variable "node_machine_type" {
  description = "Tipo de máquina dos nós. 3 nós de 2 vCPU = 6 vCPU: cabe no limite de 8 vCPU da conta de teste do Google e deixa folga para a troca de nós."
  type        = string
  default     = "e2-standard-2"
}

variable "node_min_count" {
  type    = number
  default = 2
}

variable "node_max_count" {
  type    = number
  default = 3
}

variable "use_spot" {
  description = "Spot custa bem menos, mas o Google pode retomar o nó a qualquer momento. O padrão é false: uma demonstração com prazo não pode cair por preempção. Para economizar, use -var use_spot=true."
  type        = bool
  default     = false
}

variable "master_authorized_cidrs" {
  description = "Quem pode falar com a API do cluster. Nunca 0.0.0.0/0."
  type = list(object({
    name = string
    cidr = string
  }))
}

variable "labels" {
  type = map(string)
  default = {
    app        = "f2m-teste-tecnico"
    managed-by = "terraform"
  }
}
