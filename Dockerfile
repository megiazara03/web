# Stage 1: Build Vite/React production bundle
FROM node:20-alpine AS builder
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY index.html vite.config.js ./
COPY public ./public
COPY src ./src
RUN npm run build

# Stage 2: Build minimal Go static SPA server
FROM golang:alpine AS server-builder
WORKDIR /src
RUN printf 'package main\n\
import (\n\
\t"net/http"\n\
\t"os"\n\
\t"path/filepath"\n\
)\n\
func main() {\n\
\troot := "/app/dist"\n\
\tfs := http.FileServer(http.Dir(root))\n\
\thttp.ListenAndServe(":80", http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {\n\
\t\tp := filepath.Join(root, filepath.Clean(r.URL.Path))\n\
\t\tif info, err := os.Stat(p); err != nil || info.IsDir() {\n\
\t\t\thttp.ServeFile(w, r, filepath.Join(root, "index.html"))\n\
\t\t\treturn\n\
\t\t}\n\
\t\tfs.ServeHTTP(w, r)\n\
\t}))\n\
}\n' > main.go && \
    CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -trimpath -o /server main.go

# Stage 3: Distroless static runtime (~10MB total)
FROM gcr.io/distroless/static-debian12 AS runner
COPY --from=server-builder /server /server
COPY --from=builder /app/dist /app/dist
EXPOSE 80
ENTRYPOINT ["/server"]

MAINTAINER test-error
