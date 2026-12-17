FROM ubuntu:26.04

ENV DEBIAN_FRONTEND noninteractive
# public host and port the container is reached at (both inside and outside)
ENV CPEE_HOST=localhost CPEE_PORT=8080

RUN apt-get update && apt-get install -y \
ruby \
build-essential \
ruby-dev \
libxml2-dev \
libxslt-dev \
zlib1g-dev \
libssl-dev \
librasqal-dev \
libraptor2-dev \
libicu-dev \
shared-mime-info \
redis \
vim \
curl \
nginx \
openssh-server \
gettext-base \
&& rm -rf /var/lib/apt/lists/* \
&& rm -f /etc/ssh/ssh_host_*
RUN gem install cpee \
  cpee-logging-xes-yaml \
  cpee-instantiation \
  cpee-eval-ruby
WORKDIR /srv/cpee
RUN cpee new flow
RUN cpee-instantiation new instantiation
RUN cpee-logging-xes-yaml new log
RUN cpee-eval-ruby new eval-ruby
RUN cpee cpui cpee-ui
# only models, else the .attrs files show up in the list of templates
RUN rm -f cpee-ui/templates/*.attrs
RUN cd /var/www;ln -s /srv/cpee/log/logs
RUN cd /var/www;ln -s /srv/cpee/cpee-ui flow
RUN cd /var/www;ln -s /srv/cpee/cpee-ui/js_libs js_libs
COPY index.html /var/www/index.html
# templates, filled with CPEE_HOST and CPEE_PORT by the entrypoint
COPY config.json /srv/cpee/templates/config.json
COPY nginx/localhost.conf /srv/cpee/templates/nginx.conf
COPY entrypoint.sh /entrypoint.sh

EXPOSE 8080 22

ENTRYPOINT ["/entrypoint.sh"]
