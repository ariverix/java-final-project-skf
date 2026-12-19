package dev.ariverix.shortener;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.sun.net.httpserver.HttpServer;
import dev.ariverix.shortener.core.LinkService;
import dev.ariverix.shortener.infra.FileRepository;
import dev.ariverix.shortener.infra.RandomCodes;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Duration;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

public class HttpServerAppTest {
    @TempDir
    Path tempDir;

    @Test
    void httpApiCanCreateAndListLink() throws Exception {
        Config config = new Config(Duration.ofMinutes(10), 3, 10, 5,
                tempDir.resolve("links.properties"), tempDir.resolve("session.txt"),
                "short://");
        LinkService links = new LinkService(new FileRepository(config.dataFile()),
                new RandomCodes(), config, Clock.systemUTC(), message -> { });
        HttpServer server = HttpServerApp.start(0, links);
        HttpClient client = HttpClient.newHttpClient();
        try {
            String base = "http://127.0.0.1:" + server.getAddress().getPort();
            HttpResponse<String> health = client.send(HttpRequest.newBuilder()
                    .uri(URI.create(base + "/health")).GET().build(),
                    HttpResponse.BodyHandlers.ofString());
            assertEquals(200, health.statusCode());
            assertEquals("ok\n", health.body());

            HttpResponse<String> create = client.send(HttpRequest.newBuilder()
                    .uri(URI.create(base + "/api/links"))
                    .POST(HttpRequest.BodyPublishers.ofString("https://example.org"))
                    .build(), HttpResponse.BodyHandlers.ofString());
            assertEquals(201, create.statusCode());
            assertTrue(create.body().startsWith("short://"));

            HttpResponse<String> list = client.send(HttpRequest.newBuilder()
                    .uri(URI.create(base + "/api/links")).GET().build(),
                    HttpResponse.BodyHandlers.ofString());
            assertEquals(200, list.statusCode());
            assertTrue(list.body().contains("https://example.org"));
            assertTrue(list.body().contains(create.body().trim()));
        } finally {
            server.stop(0);
        }
    }
}
