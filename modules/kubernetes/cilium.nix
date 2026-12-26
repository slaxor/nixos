{ pkgs, ... }:
let
  hubbleFqdn = "hubble.int.m11s.de";
in
{
  systemd.tmpfiles.rules = [
    "L+ /var/lib/rancher/k3s/server/manifests/cilium.yaml - - - - ${pkgs.writeText "cilium-helmchart.yaml" ''
      apiVersion: helm.cattle.io/v1
      kind: HelmChart
      metadata:
        name: cilium
        namespace: kube-system
      spec:
        repo: https://helm.cilium.io/
        chart: cilium
        version: "1.20.4"
        targetNamespace: kube-system
        bootstrap: true
        valuesContent: |-
          kubeProxyReplacement: true
          k8sServiceHost: "10.13.0.1"
          k8sServicePort: 6443
          socketLB:
            hostNamespaceOnly: true
          ipam:
            mode: kubernetes
          operator:
            replicas: 1
          hubble:
            enabled: true
            relay:
              enabled: true
              listenHost: "0.0.0.0"
            ui:
              enabled: true
              ingress:
                enabled: true
                className: traefik
                annotations:
                  cert-manager.io/cluster-issuer: letsencrypt-internal
                  traefik.ingress.kubernetes.io/router.middlewares: traefik-wireguard-only@kubernetescrd
                hosts:
                  - ${hubbleFqdn}
                tls:
                  - secretName: hubble-ui-tls
                    hosts:
                      - ${hubbleFqdn}
    ''}"
  ];
}
