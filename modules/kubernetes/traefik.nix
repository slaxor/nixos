{ pkgs, ... }:
let
  hare = import ../../hosts/hare/address.nix;
in
{
  systemd.tmpfiles.rules = [
    "L+ /var/lib/rancher/k3s/server/manifests/traefik-custom.yaml - - - - ${pkgs.writeText "traefik-helmchart.yaml" ''
      apiVersion: helm.cattle.io/v1
      kind: HelmChart
      metadata:
        name: traefik
        namespace: kube-system
      spec:
        repo: https://traefik.github.io/charts
        chart: traefik
        version: "42.3.0"
        targetNamespace: traefik
        createNamespace: true
        valuesContent: |-
          deployment:
            replicas: 1
          service:
            type: LoadBalancer
            externalTrafficPolicy: Local
            spec:
              externalIPs:
                - "${hare.ipv4.address}"
                - "10.13.0.1"
                - "${hare.ipv6.address}"
          ports:
            web:
              http:
                redirections:
                  entryPoint:
                    to: websecure
                    scheme: https
              exposedPort: 80
            websecure:
              port: 443
              exposedPort: 443
              transport:
                respondingTimeouts:
                  readTimeout: 30m
          ingressClass:
            enabled: true
            isDefaultClass: true
          providers:
            kubernetesIngress:
              enabled: true
            kubernetesCRD:
              enabled: true
          additionalArguments:
            []
          extraObjects:
            - apiVersion: traefik.io/v1alpha1
              kind: Middleware
              metadata:
                name: wireguard-only
                namespace: traefik
              spec:
                ipAllowList:
                  sourceRange:
                    - "10.13.0.0/24"
                    - "10.42.0.0/16" # pod network: hare host traffic arrives via cilium_host
    ''}"
  ];
}
