package dev.ariverix.shortener;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import dev.ariverix.shortener.core.Link;
import dev.ariverix.shortener.core.LinkService;
import dev.ariverix.shortener.infra.FileRepository;
import dev.ariverix.shortener.infra.RandomCodes;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.util.List;
import java.util.UUID;

/**
 * Minimal HTTP adapter for CI end-to-end checks and private SSH-tunnel access.
 * Not a public multi-user API: the deployment binds port 8080 to loopback.
 */
public final class HttpServerApp {
    private static final UUID DEMO_USER =
            UUID.nameUUIDFromBytes("skillfactory-ci-demo".getBytes(StandardCharsets.UTF_8));

    private HttpServerApp() {
    }

    public static void run() throws IOException {
        Config config = Config.load();
        LinkService links = new LinkService(new FileRepository(config.dataFile()),
                new RandomCodes(), config, Clock.systemUTC(), System.out::println);
        links.register(DEMO_USER);
        int port = Integer.parseInt(System.getenv().getOrDefault("PORT", "8080"));
        HttpServer server = start(port, links);
        System.out.println("HTTP service started on port " + server.getAddress().getPort());
    }

    static HttpServer start(int port, LinkService links) throws IOException {
        links.register(DEMO_USER);
        HttpServer server = HttpServer.create(new InetSocketAddress("0.0.0.0", port), 0);
        server.createContext("/health", exchange -> {
            try (exchange) {
                if (!"GET".equals(exchange.getRequestMethod())) {
                    send(exchange, 405, "Method not allowed\n");
                    return;
                }
                send(exchange, 200, "ok\n");
            }
        });
        server.createContext("/api/links", exchange -> {
            try (exchange) {
                try {
                    switch (exchange.getRequestMethod()) {
                        case "POST" -> {
                            byte[] request = exchange.getRequestBody().readNBytes(4097);
                            if (request.length > 4096) {
                                send(exchange, 413, "Request is too long\n");
                                return;
                            }
                            String url = new String(request, StandardCharsets.UTF_8).trim();
                            Link created = links.create(DEMO_USER, url, 3);
                            send(exchange, 201, links.shortUrl(created.code()) + "\n");
                        }
                        case "GET" -> {
                            List<Link> items = links.list(DEMO_USER);
                            StringBuilder response = new StringBuilder();
                            for (Link link : items) {
                                response.append(links.shortUrl(link.code()))
                                        .append(" ").append(link.url()).append("\n");
                            }
                            send(exchange, 200, response.toString());
                        }
                        default -> send(exchange, 405, "Method not allowed\n");
                    }
                } catch (IllegalArgumentException | IllegalStateException ex) {
                    send(exchange, 400, "Invalid input\n");
                } catch (IOException ex) {
                    send(exchange, 500, "Storage failure\n");
                }
            }
        });
        server.start();
        return server;
    }

    private static void send(HttpExchange exchange, int status, String text) throws IOException {
        byte[] data = text.getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().set("Content-Type", "text/plain; charset=UTF-8");
        exchange.getResponseHeaders().set("Cache-Control", "no-store");
        exchange.sendResponseHeaders(status, data.length);
        exchange.getResponseBody().write(data);
    }
}
