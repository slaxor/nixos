{ config, pkgs, ... }:
let
  fqdn = "git.int.m11s.de";
in
{
  systemd.tmpfiles.rules = [
    "L+ /var/lib/rancher/k3s/server/manifests/gitea.yaml - - - - ${pkgs.writeText "gitea-helmchart.yaml" ''
      apiVersion: helm.cattle.io/v1
      kind: HelmChart
      metadata:
        name: gitea
        namespace: kube-system
      spec:
        repo: https://dl.gitea.com/charts/
        chart: gitea
        version: "12.7.0"
        targetNamespace: gitea
        createNamespace: true
        valuesContent: |-
          ingress:
            enabled: true
            ingressClassName: traefik
            hosts:
              - host: ${fqdn}
                paths:
                  - path: /
                    pathType: Prefix
            tls:
              - secretName: gitea-tls
                hosts:
                  - ${fqdn}
            annotations:
              cert-manager.io/cluster-issuer: "letsencrypt-internal"
              traefik.ingress.kubernetes.io/router.middlewares: traefik-wireguard-only@kubernetescrd
          gitea:
            admin:
              existingSecret: gitea-admin
            config:
              server:
                DOMAIN: ${fqdn}
                ROOT_URL: https://${fqdn}
                SSH_DOMAIN: ${fqdn}
                SSH_PORT: 22
                START_SSH_SERVER: true
              database:
                DB_TYPE: sqlite3
              session:
                PROVIDER: memory
              cache:
                ADAPTER: memory
              queue:
                TYPE: level
              repository:
                DEFAULT_PRIVATE: false
              packages:
                DEFAULT_PRIVATE: false
              actions:
                ENABLED: true
              mailer:
                ENABLED: true
                PROTOCOL: smtp+starttls
                SMTP_ADDR: mail.your-server.de
                SMTP_PORT: 587
                USER: git@microprojects.de
                FROM: Your Humble GIT Servant <git@microprojects.de>
            additionalConfigSources:
              - secret:
                  secretName: gitea-mailer
          service:
            ssh:
              type: LoadBalancer
              port: 22
              externalIPs:
                - "10.13.0.1"
          postgresql:
            enabled: false
          postgresql-ha:
            enabled: false
          redis-cluster:
            enabled: false
          persistence:
            enabled: true
            size: 10Gi
    ''}"
  ];

  # the ingress only admits 10.13.0.0/24, so the host runner must use the wg address
  networking.hosts."10.13.0.1" = [ fqdn ];

  sops.secrets.gitea-smtp-pass = { };
  sops.templates."gitea-mailer.yaml" = {
    path = "/var/lib/rancher/k3s/server/manifests/gitea-mailer.yaml";
    content = ''
      apiVersion: v1
      kind: Secret
      metadata:
        name: gitea-mailer
        namespace: gitea
      stringData:
        mailer: |
          PASSWD = ${config.sops.placeholder.gitea-smtp-pass}
    '';
  };

  sops.secrets.gitea-runner-token.restartUnits = [ "gitea-runner-hare.service" ];

  services.gitea-actions-runner = {
    package = pkgs.gitea-actions-runner;
    instances.hare = {
      enable = true;
      name = "hare";
      url = "https://${fqdn}";
      tokenFile = config.sops.secrets.gitea-runner-token.path;
      labels = [ "nix:host" ];
      settings.runner.capacity = 10;
      hostPackages = with pkgs; [
        bash
        coreutils
        git
        lftp
        nix
        nodejs
        openssh
        sccache
      ];
      settings.runner.envs = {
        RUSTC_WRAPPER = "sccache";
        CARGO_INCREMENTAL = "0";
        SCCACHE_CACHE_SIZE = "20G";
      };
    };
  };
  systemd.services.gitea-runner-hare.serviceConfig.ExecPaths = [
    "-/var/lib/gitea-runner"
    "-/var/lib/private/gitea-runner"
  ];
}
