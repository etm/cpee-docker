#!/bin/bash
set -e

# ssh: host keys are created per container, not baked into the image.
# Login as root with a key: pass it in SSH_PUBLIC_KEY, or mount
# /root/.ssh/authorized_keys.
ssh-keygen -A
mkdir -p /run/sshd /root/.ssh
chmod 700 /root/.ssh
if [ -n "$SSH_PUBLIC_KEY" ] && ! grep -qxF "$SSH_PUBLIC_KEY" /root/.ssh/authorized_keys 2>/dev/null; then
  (umask 077; echo "$SSH_PUBLIC_KEY" >> /root/.ssh/authorized_keys)
fi
/usr/sbin/sshd

# public host and port: CPEE_HOST, CPEE_PORT
vars='${CPEE_HOST} ${CPEE_PORT}'
envsubst "$vars" < /srv/cpee/templates/config.json > /var/www/flow/config.json
envsubst "$vars" < /srv/cpee/templates/nginx.conf > /etc/nginx/sites-available/default
sed -i '/^:url:/d' /srv/cpee/flow/cpee.conf
echo ":url: http://$CPEE_HOST:$CPEE_PORT/flow/engine" >> /srv/cpee/flow/cpee.conf
# new instances start subprocesses with the instantiation service in this container
sed -i "s|<subprocess>.*</subprocess>|<subprocess>http-post://{127.0.0.1:$CPEE_PORT}/flow/start/url/</subprocess>|" /srv/cpee/flow/resources/properties.init
# same for the templates; the models they start are also loaded from this container.
# the instantiation service rejects the empty stream argument of old templates
find /srv/cpee/cpee-ui/templates -name '*.xml' -exec sed -i -E \
  -e '/^\s*<stream\/>\s*$/d' \
  -e "s#https?(-post)?://\{[^/]+\}/flow/start/#http-post://{127.0.0.1:$CPEE_PORT}/flow/start/#g" \
  -e "s#https?://(localhost/flow/templates|cpee\.org/flow/templates|cpee\.org/hub/server/Templates\.dir)/#http://127.0.0.1:$CPEE_PORT/flow/templates/#g" {} +
# inside the container the public host is this container (not possible for an ip)
if [[ ! "$CPEE_HOST" =~ ^[0-9.:]+$ ]] && ! grep -qwF "$CPEE_HOST" /etc/hosts; then
  echo "127.0.0.1 $CPEE_HOST" >> /etc/hosts
fi

# pidfiles left over from a previous run of this container
rm -f /srv/cpee/{flow,log,instantiation,eval-ruby}/*.pid

# the engine also starts redis and its routing workers
cd /srv/cpee/flow && ./cpee start
cd /srv/cpee/log && ./log start
cd /srv/cpee/instantiation && ./instantiation start
cd /srv/cpee/eval-ruby && ./eval-ruby start

exec nginx -g 'daemon off;'
