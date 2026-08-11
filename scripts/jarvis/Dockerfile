FROM php:8.2-apache
RUN apt-get update && apt-get install -y --no-install-recommends \
      libpng-dev libjpeg62-turbo-dev libfreetype6-dev libicu-dev libzip-dev unzip curl \
    && rm -rf /var/lib/apt/lists/*
RUN docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j"$(nproc)" gd mysqli intl zip opcache gettext \
    && a2enmod rewrite
ARG OST_VERSION=v1.18.4
RUN curl -fsSL -o /tmp/ost.zip "https://github.com/osTicket/osTicket/releases/download/${OST_VERSION}/osTicket-${OST_VERSION}.zip" \
    && unzip -q /tmp/ost.zip -d /tmp/ost \
    && rm -rf /var/www/html \
    && if [ -d /tmp/ost/upload ]; then mv /tmp/ost/upload /var/www/html; else mv /tmp/ost /var/www/html; fi \
    && chown -R www-data:www-data /var/www/html \
    && rm -rf /tmp/ost /tmp/ost.zip
RUN printf 'SetEnvIf X-Forwarded-Proto https HTTPS=on\n' > /etc/apache2/conf-enabled/forwarded-https.conf \
    && printf 'memory_limit=256M\nupload_max_filesize=16M\npost_max_size=16M\n' > /usr/local/etc/php/conf.d/osticket.ini
