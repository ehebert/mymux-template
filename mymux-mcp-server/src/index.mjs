import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import {
  CallToolRequestSchema,
  ListToolsRequestSchema,
} from "@modelcontextprotocol/sdk/types.js";
import net from "net";
import crypto from "crypto";

const TERMINAL_ID = process.env.MYMUX_TERMINAL_ID;
const SOCKET_PATH = process.env.MYMUX_SOCKET_PATH ?? "/tmp/mymux-ipc.sock";

if (!TERMINAL_ID) {
  process.stderr.write("[MCP_ERROR] MYMUX_TERMINAL_ID not set\n");
  process.exit(1);
}

// ─── IPC socket connection ────────────────────────────────────────────────────

let socketReady = false;
let socketClient = null;
let lineBuffer = "";
const pendingRequests = new Map(); // reqId → { resolve, reject, timeout }

async function connectSocket() {
  return new Promise((resolve, reject) => {
    const client = net.createConnection(SOCKET_PATH, () => {
      const hello = JSON.stringify({ type: "hello", terminal_id: TERMINAL_ID, version: 1 }) + "\n";
      client.write(hello);
    });

    client.on("data", (chunk) => {
      lineBuffer += chunk.toString("utf8");
      let nl;
      while ((nl = lineBuffer.indexOf("\n")) !== -1) {
        const line = lineBuffer.slice(0, nl);
        lineBuffer = lineBuffer.slice(nl + 1);
        if (!line.trim()) continue;
        handleLine(line, resolve, reject);
      }
    });

    client.on("error", (err) => {
      process.stderr.write(`[IPC_ERROR] ${err.message}\n`);
      reject(err);
    });

    client.on("close", () => {
      process.stderr.write("[IPC_DISCONNECT] Socket closed\n");
    });

    socketClient = client;
  });
}

function handleLine(line, helloResolve, helloReject) {
  let msg;
  try {
    msg = JSON.parse(line);
  } catch {
    process.stderr.write(`[IPC_ERROR] Malformed JSON: ${line}\n`);
    return;
  }

  if (msg.type === "hello_ack") {
    if (msg.status === "ok") {
      socketReady = true;
      helloResolve?.();
    } else {
      helloReject?.(new Error(msg.message ?? "hello_ack error"));
    }
    return;
  }

  const pending = pendingRequests.get(msg.req_id);
  if (pending) {
    clearTimeout(pending.timeout);
    pendingRequests.delete(msg.req_id);
    if (msg.status === "ok") {
      pending.resolve(msg);
    } else {
      pending.reject(new Error(msg.message ?? "IPC error"));
    }
  }
}

function sendRequest(type, payload, timeoutMs = 10_000) {
  const reqId = crypto.randomUUID();
  const msg = JSON.stringify({ type, req_id: reqId, terminal_id: TERMINAL_ID, ...payload }) + "\n";

  return new Promise((resolve, reject) => {
    const timeout = setTimeout(() => {
      pendingRequests.delete(reqId);
      reject(new Error(`IPC request timed out: ${type}`));
    }, timeoutMs);

    pendingRequests.set(reqId, { resolve, reject, timeout });
    socketClient?.write(msg);
  });
}

// ─── MCP server setup ─────────────────────────────────────────────────────────

const server = new Server(
  { name: "mymux", version: "1.0.0" },
  { capabilities: { tools: {} } }
);

server.setRequestHandler(ListToolsRequestSchema, async () => ({
  tools: [
    {
      name: "set_working_directory",
      description: "Report this session's actual working directory. Call this FIRST on every session start.",
      inputSchema: {
        type: "object",
        properties: { path: { type: "string", description: "Absolute path to working directory" } },
        required: ["path"],
      },
    },
    {
      name: "log_activity",
      description: "Record a timestamped activity entry in the mymux activity panel.",
      inputSchema: {
        type: "object",
        properties: { message: { type: "string", description: "Activity message (max 1000 chars)" } },
        required: ["message"],
      },
    },
    {
      name: "set_terminal_title",
      description: "Update this session's display name in the mymux sidebar.",
      inputSchema: {
        type: "object",
        properties: { title: { type: "string", description: "New display name" } },
        required: ["title"],
      },
    },
    {
      name: "notify_user",
      description: "Send a notification to the developer.",
      inputSchema: {
        type: "object",
        properties: {
          message: { type: "string", description: "Notification message" },
          urgency: {
            type: "string",
            enum: ["low", "normal", "critical"],
            description: "low=badge only; normal=OS notification; critical=notification+dock bounce",
          },
        },
        required: ["message"],
      },
    },
    {
      name: "request_user_input",
      description: "Present a native dialog to the developer and wait for their response.",
      inputSchema: {
        type: "object",
        properties: {
          question: { type: "string", description: "Question to display" },
          options: {
            type: "array",
            items: { type: "string" },
            maxItems: 3,
            description: "Optional button labels (up to 3). Omit for free-text input.",
          },
        },
        required: ["question"],
      },
    },
  ],
}));

server.setRequestHandler(CallToolRequestSchema, async (request) => {
  const { name, arguments: args } = request.params;

  if (!socketReady) {
    return { content: [{ type: "text", text: "Error: IPC socket not ready" }], isError: true };
  }

  try {
    switch (name) {
      case "set_working_directory": {
        await sendRequest("set_working_directory", { path: args.path });
        return { content: [{ type: "text", text: "Working directory set." }] };
      }

      case "log_activity": {
        await sendRequest("log_activity", { message: args.message });
        return { content: [{ type: "text", text: "Activity logged." }] };
      }

      case "set_terminal_title": {
        await sendRequest("set_terminal_title", { title: args.title });
        return { content: [{ type: "text", text: "Title updated." }] };
      }

      case "notify_user": {
        await sendRequest("notify_user", {
          message: args.message,
          urgency: args.urgency ?? "normal",
        });
        return { content: [{ type: "text", text: "Notification sent." }] };
      }

      case "request_user_input": {
        // 5-minute timeout for user input requests
        const payload = { question: args.question };
        if (args.options) payload.options = args.options;
        const response = await sendRequest("request_user_input", payload, 5 * 60 * 1000);
        const text = response.response ?? response.message ?? "No response";
        return { content: [{ type: "text", text }] };
      }

      default:
        return {
          content: [{ type: "text", text: `Unknown tool: ${name}` }],
          isError: true,
        };
    }
  } catch (err) {
    return {
      content: [{ type: "text", text: `Error: ${err.message}` }],
      isError: true,
    };
  }
});

// ─── Start ───────────────────────────────────────────────────────────────────

await connectSocket();
process.stderr.write(`[MCP_START] terminal_id=${TERMINAL_ID} socket=${SOCKET_PATH}\n`);

const transport = new StdioServerTransport();
await server.connect(transport);
