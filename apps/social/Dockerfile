FROM node:24-alpine
WORKDIR /srv/ritual
COPY server.mjs providers.mjs ./
RUN mkdir /data && chown node:node /data
USER node
ENV BIND=0.0.0.0 PORT=3820 SOCIAL_DB=/data/social.sqlite
EXPOSE 3820
HEALTHCHECK --interval=30s --timeout=5s CMD ["node","-e","fetch('http://127.0.0.1:'+process.env.PORT+'/social/status').then(r=>process.exit(r.ok?0:1))"]
CMD ["node","server.mjs"]
