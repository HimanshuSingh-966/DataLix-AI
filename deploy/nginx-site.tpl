# HTTP-only vhost. certbot --nginx adds the 443 block and the 80->443 redirect.
server {
    listen 80;
    server_name ${DOMAIN};

    # App caps uploads at ~50MB; allow multipart overhead.
    client_max_body_size 60M;

    location / {
        proxy_pass http://127.0.0.1:${PORT};
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        # Long AI/agent requests, avoids 504.
        proxy_read_timeout 300s;
    }
}
