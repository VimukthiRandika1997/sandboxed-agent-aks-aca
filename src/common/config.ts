// Copyright (c) Microsoft Corporation.
// Licensed under the MIT license.

import { readFileSync } from "node:fs";
import { z } from "zod";

/**
 * Non-secret configuration shared by the controller, the brain and the lab scripts.
 * `openaiEndpoint`/`openaiDeployment` keep their Terraform output names; they point at
 * the Microsoft Foundry resource and model deployment.
 */
export const configSchema = z.object({
  subscriptionId: z.uuid(),
  resourceGroup: z.string().min(1),
  sandboxGroup: z.string().min(1),
  sandboxRegion: z.string().regex(/^[a-z][a-z0-9]+$/),
  sandboxDisk: z.string().min(1).default("agent-hands"),
  warmPoolSize: z.number().int().min(0).max(5).default(0),
  warmMaxAgeSeconds: z.number().int().min(60).max(3600).default(1800),
  /** How long a detached session keeps its sandbox before the controller deletes it. */
  sessionIdleSeconds: z.number().int().min(30).max(14400).default(900),
  managedIdentityClientId: z.uuid(),
  tenantId: z.uuid(),
  registryServer: z.string().min(1),
  clusterName: z.string().min(1),
  openaiEndpoint: z.url({ protocol: /^https$/ }),
  openaiDeployment: z.string().min(1),
  image: z.string().regex(/^\S+$/).optional(),
  repoUrl: z.url({ protocol: /^https$/ }).default("https://github.com/ng-jianshn/teams-app"),
  controllerUrl: z.url({ protocol: /^http$/ }).default("http://controller:8080"),
});
export type Config = z.infer<typeof configSchema>;

export function parseConfig(raw: unknown): Config {
  return configSchema.parse(raw);
}

/** CONFIG_JSON wins, then the file named by CONFIG_FILE (default config.local.json). */
export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const text = env.CONFIG_JSON ?? readFileSync(env.CONFIG_FILE ?? "config.local.json", "utf8");
  return parseConfig(JSON.parse(text));
}

/** Foundry exposes an OpenAI-compatible v1 surface under the resource origin. */
export function foundryBaseUrl(config: Pick<Config, "openaiEndpoint">): string {
  return `${new URL(config.openaiEndpoint).origin}/openai/v1/`;
}

export const SESSION_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
export const isSessionId = (value: unknown): value is string => typeof value === "string" && SESSION_ID.test(value);
