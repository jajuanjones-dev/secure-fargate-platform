// A deliberately tiny app: the "test signal" that proves the platform works.
// No npm dependencies at all = nothing third-party to patch = smaller attack surface.
const http = require("http");

const PORT = process.env.PORT || 3000;
const VERSION = process.env.APP_VERSION || "dev";

const server = http.createServer((req, res) => {
  // Health check the load balancer calls to decide if this copy is healthy
  if (req.url === "/health") {
    res.writeHead(200, { "Content-Type": "application/json" });
    return res.end(JSON.stringify({ status: "ok" }));
  }

  res.writeHead(200, { "Content-Type": "text/html" });
  res.end(`<h1>Secure Fargate Platform</h1><p>Version: ${VERSION}</p>`);
});

server.listen(PORT, () => console.log(`listening on ${PORT}`));
