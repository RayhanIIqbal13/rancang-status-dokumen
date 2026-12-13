# ==============================================================================
# SIM-KEUANGAN FSTI ITK (SAK ITK) — Production Multi-Stage Dockerfile
# Optimized for Server FSTI ITK (Dokploy, 1 GB RAM / 1 CPU, MySQL, Port 8080)
# Based on official Panduan Pengguna Server FSTI v1.2 (serversideup/php:8.3-fpm-nginx)
# ==============================================================================

# --- Stage 1: Install PHP Production Dependencies (Composer) ---
FROM composer:2 AS vendor-builder
WORKDIR /app

COPY composer.json composer.lock ./
RUN composer install \
    --no-dev \
    --prefer-dist \
    --no-interaction \
    --no-progress \
    --no-scripts \
    --optimize-autoloader

# --- Stage 2: Build Frontend Assets (React 19 + Inertia + Tailwind v4 + Vite 6) ---
FROM node:22-slim AS frontend-builder
WORKDIR /app

ENV NODE_OPTIONS="--max-old-space-size=768"

COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY vite.config.js tsconfig.json ./
COPY resources ./resources
COPY public ./public
COPY --from=vendor-builder /app/vendor ./vendor

RUN npm run build

# --- Stage 3: Final Production Runtime (serversideup/php:8.3-fpm-nginx, Port 8080) ---
FROM serversideup/php:8.3-fpm-nginx

USER root
WORKDIR /var/www/html

# Copy application source & built artifacts
COPY --chown=www-data:www-data . .
COPY --from=vendor-builder --chown=www-data:www-data /app/vendor ./vendor
COPY --from=frontend-builder --chown=www-data:www-data /app/public/build ./public/build

# Install custom idempotent initialization hook (migrate, storage:link, auto-seed if empty, optimize)
COPY --chmod=755 docker/99-sak-itk-init.sh /etc/entrypoint.d/99-sak-itk-init.sh

# Normalize Windows CRLF -> Unix LF, clean dev artifacts, prepare storage & permissions
RUN sed -i 's/\r$//' /etc/entrypoint.d/99-sak-itk-init.sh \
    && rm -f public/hot \
    && mkdir -p \
        storage/app/public/proposals \
        storage/app/public/pendukung \
        storage/app/public/bukti_pengeluaran \
        storage/app/private \
        storage/framework/cache/data \
        storage/framework/sessions \
        storage/framework/views \
        storage/logs \
        bootstrap/cache \
    && cp -f docker/sample_proposal_kegiatan.pdf storage/app/public/proposals/sample_proposal_kegiatan.pdf || true \
    && chown -R www-data:www-data /var/www/html/storage /var/www/html/bootstrap/cache /var/www/html/public \
    && chmod -R 775 /var/www/html/storage /var/www/html/bootstrap/cache \
    && su -s /bin/sh www-data -c "php artisan package:discover --ansi"

# Production runtime defaults (all overridable via Dokploy Environment tab)
ENV APP_NAME="SIM-Keuangan FSTI ITK" \
    APP_ENV=production \
    APP_DEBUG=false \
    APP_TIMEZONE=Asia/Makassar \
    APP_LOCALE=id \
    FORCE_HTTPS=true \
    SSL_MODE=off \
    AUTORUN_ENABLED=false \
    AUTO_SEED_DEMO=true \
    PHP_UPLOAD_MAX_FILE_SIZE=20M \
    PHP_POST_MAX_SIZE=25M \
    PHP_MEMORY_LIMIT=256M \
    NGINX_CLIENT_MAX_BODY_SIZE=25M \
    LOG_CHANNEL=stderr \
    SESSION_DRIVER=database \
    SESSION_LIFETIME=120 \
    SESSION_SECURE_COOKIE=true \
    SESSION_SAME_SITE=lax \
    CACHE_STORE=database \
    QUEUE_CONNECTION=sync \
    FILESYSTEM_DISK=local

USER www-data
EXPOSE 8080
