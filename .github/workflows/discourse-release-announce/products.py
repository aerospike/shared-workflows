"""Product title and body phrases from the release procedure.

Source: Confluence page 2539651303. Title and body phrases differ per product.
{version} is the version text the caller passes, including a leading v when
that product's examples include one.
"""

from __future__ import annotations

from typing import Optional


def _entry(title: str, link: str, *, internal: bool = False, verb: str = "was", kind: str = "standard") -> dict:
    return {"kind": kind, "title": title, "link": link, "internal": internal, "verb": verb}


_CATALOG = {
    "skyhook": _entry("Aerospike Skyhook version {version} ({date})", "Aerospike Skyhook version {version}"),
    "backup-cli": _entry("Aerospike Backup CLI {version} ({date})", "Aerospike Backup CLI version {version}", internal=True),
    "backup-service": _entry("Aerospike Backup Service Release {version} ({date})", "Aerospike Backup Service version {version}"),
    "go-backup-library": _entry("Aerospike Go Backup Library {version} ({date})", "Aerospike Go Backup Library version {version}", internal=True),
    "blob-finder": _entry("Aerospike Blob Finder {version} ({date})", "Aerospike Blob Finder version {version}", internal=True),
    "c-client": _entry("Aerospike C Client Release {version} ({date})", "Aerospike C client version {version}"),
    "csharp-client": _entry("Aerospike C# Client Release {version} ({date})", "Aerospike C# client version {version}"),
    "csharp-proxy": _entry("Aerospike C# Proxy Client Release {version} ({date})", "Aerospike C# Proxy Client version {version}"),
    "go-client": _entry("Aerospike Go Client Release {version} ({date})", "Aerospike Go client version {version}"),
    "go-proxy": _entry("Aerospike Go Proxy Client Release {version} ({date})", "Aerospike Go Proxy Client version {version}"),
    "java-client": _entry("Aerospike Java Client Library Release {version} ({date})", "Aerospike Java Client Library version {version}"),
    "java-proxy": _entry("Aerospike Java Proxy Client Release {version} ({date})", "Aerospike Java Proxy Client version {version}"),
    "java-sdk": _entry("Aerospike Java SDK Release {version} ({date})", "Aerospike Java SDK version {version}"),
    "nodejs-client": _entry("Aerospike Node.js Client Release {version} ({date})", "Aerospike Node.js client version {version}"),
    "php-client": _entry("Aerospike PHP(PHP8) Client Release {version} ({date})", "Aerospike PHP(PHP8) client version {version}"),
    "python-client": _entry("Aerospike Python Client Release {version} ({date})", "Aerospike Python client version {version}"),
    "python-native": _entry("Aerospike Python (async) client version {version} ({date})", "Aerospike Python (async) client version {version}", internal=True),
    "python-sdk": _entry("Aerospike Python SDK Release {version} ({date})", "Aerospike Python SDK version {version}"),
    "rest-gateway": _entry("Aerospike REST Gateway Release {version} ({date})", "Aerospike REST Gateway version {version}"),
    "ruby-client": _entry("Aerospike Ruby Client Release {version} ({date})", "Aerospike Ruby client version {version}"),
    "rust-client": _entry("Aerospike Rust Client Release {version} ({date})", "Aerospike Rust client version {version}"),
    "connect-trino": _entry("Aerospike Connect for Trino {version} ({date})", "Aerospike Connect for Trino version {version}"),
    "connect-spark": _entry("Aerospike Connect for Spark {version} ({date})", "Aerospike Connect for Spark version {version}"),
    "sql-starburst": _entry("Aerospike SQL Powered by Starburst {version} ({date})", "Aerospike SQL Powered by Starburst version {version}"),
    "aerospike-proxy": _entry("Aerospike Proxy {version} ({date})", "Aerospike Proxy version {version}"),
    "connect-elasticsearch-sdk": _entry("Aerospike Connect Elasticsearch Outbound SDK {version} ({date})", "Aerospike Connect Elasticsearch Outbound SDK version {version}"),
    "connect-inbound-sdk": _entry("Aerospike Connect Inbound SDK {version} ({date})", "Aerospike Connect Inbound SDK version {version}"),
    "connect-outbound-sdk": _entry("Aerospike Connect Outbound SDK {version} ({date})", "Aerospike Connect Outbound SDK version {version}"),
    "connect-elasticsearch": _entry("Aerospike Connect for Elasticsearch Release {version} ({date})", "Aerospike Connect for Elasticsearch Release {version}"),
    "connect-esp": _entry("Aerospike Connect for Event Stream Processing (ESP) - Outbound {version} ({date})", "Aerospike Connect for Event Stream Processing (ESP) - Outbound version {version}"),
    "connect-jms-inbound": _entry("Aerospike Connect for JMS - Inbound {version} ({date})", "Aerospike Connect for JMS - Inbound version {version}"),
    "connect-jms-outbound": _entry("Aerospike Connect for JMS - Outbound {version} ({date})", "Aerospike Connect for JMS - Outbound version {version}"),
    "connect-kafka-inbound": _entry("Aerospike Connect for Kafka - Inbound {version} ({date})", "Aerospike Connect for Kafka - Inbound version {version}"),
    "connect-kafka-outbound": _entry("Aerospike Connect for Kafka - Outbound {version} ({date})", "Aerospike Connect for Kafka - Outbound version {version}"),
    "connect-pulsar-inbound": _entry("Aerospike Connect for Pulsar - Inbound {version} ({date})", "Aerospike Connect for Pulsar - Inbound version {version}"),
    "connect-pulsar-outbound": _entry("Aerospike Connect for Pulsar - Outbound {version} ({date})", "Aerospike Connect for Pulsar - Outbound version {version}"),
    "connect-xdr-proxy": _entry("Aerospike Connect XDR-Proxy {version} ({date})", "Aerospike Connect XDR-Proxy version {version}"),
    "data-browser": _entry("Aerospike Data Browser Release {version} ({date})", "Aerospike Data Browser version {version}"),
    "document-api-csharp": _entry("Aerospike Document API (C#) version {version} ({date})", "Aerospike Document API (C#) version {version}"),
    "document-api-go": _entry("Aerospike Document API (Go) version {version} ({date})", "Aerospike Document API (Go) version {version}"),
    "document-api-java": _entry("Aerospike Document API (Java) version {version} ({date})", "Aerospike Document API (Java) version {version}"),
    "document-api-python": _entry("Aerospike Document API (Python) version {version} ({date})", "Aerospike Document API (Python) version {version}"),
    "expressions-dsl-java": _entry("Aerospike Expression Domain-Specific Language (DSL) Java version {version} ({date})", "Aerospike Expression Domain-Specific Language (DSL) Java version {version}", internal=True),
    "java-object-mapper": _entry("Aerospike Java Object Mapper version {version} ({date})", "Aerospike Java Object Mapper version {version}"),
    "java-sdk-object-mapper": _entry("Aerospike Java SDK Object Mapper version {version} ({date})", "Aerospike Java SDK Object Mapper version {version}"),
    "jdbc-driver": _entry("Aerospike JDBC Driver version {version} ({date})", "Aerospike JDBC Driver version {version}"),
    "reactive-java-client": _entry("Aerospike Reactive Java Client version {version} ({date})", "Aerospike Reactive Java Client version {version}"),
    "spring-data": _entry("Spring Data Aerospike Release {version} ({date})", "Spring Data Aerospike version {version}"),
    "spring-data-starters": _entry("Spring Data Aerospike Starters Release {version} ({date})", "Spring Data Aerospike Starters version {version}", internal=True),
    "vault-plugin": _entry("Vault plugin for Aerospike Release {version} ({date})", "Vault plugin for Aerospike version {version}"),
    "graph-bulk-loader": _entry("Aerospike Graph Bulk Loader {version} ({date})", "Aerospike Graph Bulk Loader Release {version}"),
    "graph-service": _entry("Aerospike Graph Service {version} ({date})", "Aerospike Graph Service Release {version}"),
    "aerolab": _entry("AeroLab {version} ({date})", "AeroLab version {version}"),
    "act": _entry("Aerospike Certification Tool (ACT) version {version} ({date})", "Aerospike Certification Tool (ACT) version {version}"),
    "monitoring-stack": _entry("Aerospike Monitoring Stack Release {version} ({date})", "Aerospike Monitoring Stack version {version}"),
    "prometheus-exporter": _entry("Aerospike Prometheus Exporter Release {version} ({date})", "Aerospike Prometheus Exporter version {version}"),
    "secret-agent": _entry("Aerospike Secret Agent {version} ({date})", "Aerospike Secret Agent version {version}"),
    "asmt": _entry("Aerospike Shared-Memory Tool (ASMT) {version} ({date})", "Aerospike Shared-Memory Tool (ASMT) version {version}"),
    "asvalidation": _entry("Aerospike Validation Tool (ASVALIDATION) {version} ({date})", "Aerospike Validation Tool (ASVALIDATION) version {version}"),
    "kubernetes-operator": _entry("Aerospike Kubernetes Operator {version} ({date})", "Aerospike Kubernetes Operator version {version}"),
    "kubernetes-cli": _entry("Aerospike Kubernetes Command Line Tool version {version} ({date})", "Aerospike Kubernetes Command Line Tool version {version}"),
    "kubernetes-init": _entry("Aerospike Kubernetes initContainer image version {version} ({date})", "Aerospike Kubernetes initContainer image version {version}"),
    "management-library": _entry("Aerospike Management Library {version} ({date})", "Aerospike Management Library version {version}"),
    "helm-community": _entry("Helm chart for Aerospike (Community Edition) on Kubernetes {version} ({date})", "Helm chart for Aerospike (Community Edition) on Kubernetes version {version}"),
    "helm-enterprise": _entry("Helm chart for Aerospike (Enterprise Edition) on Kubernetes version {version} ({date})", "Helm chart for Aerospike (Enterprise Edition) on Kubernetes version {version}"),
    "avs": _entry("Aerospike Vector Search (AVS) Release {version} ({date})", "Aerospike Vector Search (AVS) version {version}"),
    "asvec": _entry("Aerospike Vector Search (AVS) CLI Tool (asvec) Release {version} ({date})", "Aerospike Vector Search (AVS) CLI Tool (asvec) version {version}"),
    "avs-go-client": _entry("Aerospike Vector Search (AVS) Go Client Release {version} ({date})", "Aerospike Vector Search (AVS) Go Client version {version}"),
    "avs-java-client": _entry("Aerospike Vector Search (AVS) Java Client Release {version} ({date})", "Aerospike Vector Search (AVS) Java Client version {version}"),
    "avs-python-client": _entry("Aerospike Vector Search (AVS) Python Client Release {version} ({date})", "Aerospike Vector Search (AVS) Python Client version {version}"),
    "avs-examples": _entry("Aerospike Vector Search (AVS) Examples Release {version} ({date})", "Aerospike Vector Search (AVS) Examples version {version}"),
    "avs-langchain": _entry("Aerospike Vector Search (AVS) LangChain Release {version} ({date})", "Aerospike Vector Search (AVS) LangChain version {version}"),
    "asloader": _entry("Aerospike Loader Release {version} ({date})", "Aerospike Loader version {version}"),
    "tools": _entry("Aerospike Tools Release {version} ({date})", "Aerospike Tools version {version}"),
    "asadm": _entry("Aerospike Admin (ASADM) {version} ({date})", "Aerospike Admin (ASADM) version {version}"),
    "asbackup": _entry("Aerospike Backup/Restore (ASBACKUP/RESTORE) {version} ({date})", "Aerospike Backup/Restore (ASBACKUP/ASRESTORE) version {version}"),
    "asbench": _entry("Aerospike Benchmark (ASBENCH) {version} ({date})", "Aerospike Benchmark (ASBENCH) version {version}"),
    "java-benchmark": _entry("Aerospike Java Benchmark {version} ({date})", "Aerospike Java Benchmark version {version}"),
    "asconfig": _entry("Aerospike Configuration Tools (ASCONFIG) {version} ({date})", "Aerospike Configuration Tool (ASCONFIG) version {version}"),
    "aql": _entry("Aerospike Quick Lookup (AQL) {version} ({date})", "Aerospike Quick Lookup (AQL) version {version}"),
    "uda": _entry("Aerospike Unique Data Agent (UDA) {version} ({date})", "Aerospike Unique Data Agent (UDA) version {version}", internal=True),
    "database": _entry("Aerospike Database {version} ({date})", "Aerospike Database version {version}"),
    "database-community": _entry("Aerospike Server Community Edition (CE) {version} ({date})", "Aerospike Server Community Edition (CE) version {version}"),
    "database-hotfix": _entry("Aerospike Database {versions} Hotfix Release ({date})", "Aerospike Database {version}", kind="hotfix"),
}

_HELM = _entry(
    "Aerospike Kubernetes Operator Helm Chart {version} & Aerospike Operator (Custom Resource) Helm Chart {version} ({date})",
    "Aerospike Kubernetes Operator Helm Chart version {version} and Aerospike Operator (Custom Resource) Helm Chart version {version}",
    verb="were",
)
_CATALOG["kubernetes-operator-helm"] = _HELM
_CATALOG["cluster-helm"] = _HELM

_ALIASES = {
    "connect-for-trino": "connect-trino",
    "connect-for-spark": "connect-spark",
    "hotfix": "database-hotfix",
    "database-hot-fix": "database-hotfix",
    "helm-ce": "helm-community",
    "helm-ee": "helm-enterprise",
}


def lookup_product(name: str) -> Optional[dict]:
    key = name.strip().lower().replace(" ", "-")
    key = _ALIASES.get(key, key)
    spec = _CATALOG.get(key)
    if spec is None:
        return None
    return {"key": key, **spec}
