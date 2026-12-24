// Copyright (c) Microsoft Corporation.
// Licensed under the MIT license.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { parse } from "yaml";
import { foundryBaseUrl, parseConfig } from "../src/common/config.js";
import { installPolicy, offlinePolicy } from "../src/common/sandbox.js";
import { renderBrainJob, renderManifests, renderSessionJob } from "../scripts/render.js";

const config = parseConfig({
  subscriptionId: "bb608350-d9c5-4b2a-b61e-6df4034dbf07",
  resourceGroup: "rg",
  sandboxGroup: "sg",
  sandboxRegion: "eastus2",
  managedIdentityClientId: "114fe2c5-976a-4b4e-a508-3a5f4e00ff58",
  tenantId: "16b3c013-d300-468d-ac64-7eda0820b6d3",
  registryServer: "example.azurecr.io",
  clusterName: "aks",
  openaiEndpoint: "https://example-foundry.services.ai.azure.com/openai",
  openaiDeployment: "gpt-6-luna",
  image: "example.azurecr.io/agent-lab:1",
});

test("Foundry base URL is the OpenAI-compatible v1 route on the resource origin", () => {
  assert.equal(foundryBaseUrl(config), "https://example-foundry.services.ai.azure.com/openai/v1/");
});

test("the reference sandbox policy file equals the deny-all policy used in code", () => {
  const file = JSON.parse(readFileSync("policies/sandbox-egress.json", "utf8"));
  assert.equal(file.defaultAction, offlinePolicy.defaultAction);
  assert.deepEqual(file.rules, offlinePolicy.rules);
  assert.deepEqual(file.hostRules, offlinePolicy.hostRules);
  assert.equal(installPolicy.rules?.length, 1);
  assert.deepEqual(installPolicy.rules?.[0]?.match?.methods, ["GET", "HEAD"]);
});

test("rendered workloads are restricted, use workload identity, and get narrow egress", () => {
  const manifests = renderManifests(config);
  const controller = parse(manifests["controller"] ?? "");
  const pod = controller.spec.template;
  assert.equal(pod.metadata.labels["azure.workload.identity/use"], "true");
  assert.equal(pod.spec.serviceAccountName, "brain");
  const container = pod.spec.containers[0];
  assert.equal(container.securityContext.readOnlyRootFilesystem, true);
  assert.equal(container.securityContext.allowPrivilegeEscalation, false);
  const brain = parse(manifests["brain-policy"] ?? "");
  const hosts = brain.spec.egress.flatMap((rule: { toFQDNs?: { matchName?: string }[] }) => rule.toFQDNs ?? []).map((f: { matchName?: string }) => f.matchName);
  assert.ok(hosts.includes("github.com"));
  assert.ok(hosts.includes("example-foundry.services.ai.azure.com"));
  assert.ok(!JSON.stringify(manifests).includes("claimToken"), "the token is never rendered");
});

test("a brain job passes the pod identity as env and an optional task", () => {
  const job = parse(renderBrainJob(config, "20260101000000", "do the thing"));
  assert.equal(job.metadata.name, "brain-20260101000000");
  const env = job.spec.template.spec.containers[0].env;
  assert.ok(env.some((e: { name: string }) => e.name === "POD_NAME"));
  assert.ok(env.some((e: { name: string; value?: string }) => e.name === "TASK_PROMPT" && e.value === "do the thing"));
  assert.equal(job.spec.template.spec.restartPolicy, "Never");
});

test("a session job carries the session id and command as env and runs the session entry point", () => {
  const sessionId = "55555555-5555-4555-8555-555555555555";
  const job = parse(renderSessionJob(config, "20260101000000", { sessionId, command: "echo hi", end: true }));
  assert.equal(job.metadata.name, "session-20260101000000");
  const container = job.spec.template.spec.containers[0];
  assert.deepEqual(container.command, ["node", "dist/brain/session.js"]);
  const value = (name: string) => container.env.find((e: { name: string }) => e.name === name)?.value;
  assert.equal(value("SESSION_ID"), sessionId);
  assert.equal(value("COMMAND"), "echo hi");
  assert.equal(value("END"), "1");
});
