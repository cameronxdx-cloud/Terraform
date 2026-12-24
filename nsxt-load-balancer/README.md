# NSX-T load balancer

Creates a native NSX-T load balancer on an existing Tier-1 gateway: load
balancer service, HTTP health monitor, server pool (SNAT Automap) and virtual
server. Setting `certificate_name` adds HTTPS on 443 and redirects HTTP to it.

## Before you apply

These are not managed here:

- The Tier-1 gateway has an Edge cluster and no other load balancer.
- The Tier-1 advertises **All LB VIP Routes**, and the Tier-0 redistributes them.
- The firewall lets the load balancer reach the servers on `server_port`.

## Use

```bash
export NSXT_MANAGER_HOST=nsx.example.com
export NSXT_USERNAME=admin
read -rs NSXT_PASSWORD && export NSXT_PASSWORD

cp terraform.tfvars.example terraform.tfvars   # then edit it
terraform init
terraform plan
terraform apply
```

If NSX Manager uses a self-signed certificate, set `NSXT_CA_FILE` to its CA
certificate.
