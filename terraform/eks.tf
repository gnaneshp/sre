module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = var.cluster_name
  cluster_version = "1.37"

  subnet_ids = module.vpc.private_subnets
  vpc_id     = module.vpc.vpc_id

  cluster_endpoint_public_access  = true
  cluster_endpoint_private_access = true

  eks_managed_node_groups = {
    dev = {
      instance_types = ["t3.micro"]

      min_size     = 1
      max_size     = 3
      desired_size = 3
    }
	
	monitoring = {
    instance_types = ["t3.medium"]

    min_size     = 1
    max_size     = 1
    desired_size = 1

    labels = {
      workload = "monitoring"
    }
  }
  }

  access_entries = {

  # GitHub Actions access
  github_actions = {
    principal_arn = "arn:aws:iam::731872836666:role/github-actions-sre-role"

    policy_associations = {
      deploy = {
        policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"

        access_scope = {
          type       = "namespace"
          namespaces = ["default"]
        }
      }
    }
  }

  # Local administrator access
  sre_admin = {
    principal_arn = "arn:aws:iam::731872836666:root"

    policy_associations = {
      admin = {
        policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

        access_scope = {
          type = "cluster"
        }
      }
    }
  }
}
}