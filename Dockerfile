FROM germanedge-docker.artifactory.new-solutions.com/edge-one/ge-ubuntu-generic:6.1.0

ARG zookeper_version=3.8.8

ENV ZOOKEEPER_VERSION=$zookeper_version
ENV PORT=2181
ENV SERVICENAME=zookeeper
ENV CONSUL_TAGS='"web","application"'
ENV JAVA_VERSION=17
ENV JMX_EXPORTER_VERSION=0.18.0
ENV EXTERNAL_APP_NAME=$SERVICENAME
ENV EXTERNAL_APP_VERSION=$ZOOKEEPER_VERSION

USER root

RUN apt-get update \
  && apt-get install -y openjdk-17-jre-headless supervisor \
  && apt-get clean

#set permission for java certificates
RUN chown edgeone:edgeone /etc/default/cacerts
RUN chown edgeone:edgeone /etc/ssl/certs/java/cacerts

#Download Zookeeper
RUN --mount=type=secret,id=maven_artifactory_user,required=true \
    --mount=type=secret,id=maven_artifactory_password,required=true \
    curl --fail https://archive.apache.org/dist/zookeeper/zookeeper-${ZOOKEEPER_VERSION}/apache-zookeeper-${ZOOKEEPER_VERSION}-bin.tar.gz -o /tmp/zookeeper.tar.gz \
  && tar -xzf /tmp/zookeeper.tar.gz -C /opt \
  && mv /opt/apache-zookeeper-${ZOOKEEPER_VERSION}-bin /opt/zookeeper \
  && cd /opt/zookeeper/lib \
  && { [ -f jackson-databind-2.22.3.jar ] || { echo "expected jackson-databind-2.22.3.jar in /opt/zookeeper/lib, found: $(ls /opt/zookeeper/lib | tr '\n' ' ')" >&2; exit 1; }; } \
  && rm -f jackson-databind-2.22.3.jar \
  && curl --fail --show-error --silent --location --retry 3 -u "$(cat /run/secrets/maven_artifactory_user):$(cat /run/secrets/maven_artifactory_password)" https://artifactory.new-solutions.com/artifactory/germanedge-maven/com/fasterxml/jackson/core/jackson-databind/2.22.4/jackson-databind-2.22.4.jar -o jackson-databind-2.22.4.jar \
  && { [ -f snappy-java-1.1.10.5.jar ] || { echo "expected snappy-java-1.1.10.5.jar in /opt/zookeeper/lib, found: $(ls /opt/zookeeper/lib | tr '\n' ' ')" >&2; exit 1; }; } \
  && rm -f snappy-java-1.1.10.5.jar \
  && curl --fail --show-error --silent --location --retry 3 -u "$(cat /run/secrets/maven_artifactory_user):$(cat /run/secrets/maven_artifactory_password)" https://artifactory.new-solutions.com/artifactory/germanedge-maven/org/xerial/snappy/snappy-java/1.1.10.10/snappy-java-1.1.10.10.jar -o snappy-java-1.1.10.10.jar \
  && { [ -f jline-3.30.14-jdk8.jar ] || { echo "expected jline-3.30.14-jdk8.jar in /opt/zookeeper/lib, found: $(ls /opt/zookeeper/lib | tr '\n' ' ')" >&2; exit 1; }; } \
  && rm -f jline-3.30.14-jdk8.jar \
  && curl --fail --show-error --silent --location --retry 3 -u "$(cat /run/secrets/maven_artifactory_user):$(cat /run/secrets/maven_artifactory_password)" https://artifactory.new-solutions.com/artifactory/germanedge-maven/org/jline/jline/3.30.17/jline-3.30.17-jdk8.jar -o jline-3.30.17-jdk8.jar \
  && rm -rf /tmp/zookeeper.tar.gz

#Configure
RUN mv /opt/zookeeper/conf/zoo_sample.cfg /opt/zookeeper/conf/zoo.cfg

ENV JAVA_HOME=/usr/lib/jvm/java-${JAVA_VERSION}-openjdk-amd64
ENV ZK_HOME=/opt/zookeeper
RUN sed  -i "s|/tmp/zookeeper|$ZK_HOME/data|g" $ZK_HOME/conf/zoo.cfg; mkdir $ZK_HOME/data

RUN --mount=type=secret,id=maven_artifactory_user,required=true \
    --mount=type=secret,id=maven_artifactory_password,required=true \
    mkdir -p /opt/prometheus/ \
  && curl --fail --show-error --silent --location --retry 3 \
       -u "$(cat /run/secrets/maven_artifactory_user):$(cat /run/secrets/maven_artifactory_password)" \
       "https://artifactory.new-solutions.com/artifactory/germanedge-maven/io/prometheus/jmx/jmx_prometheus_javaagent/${JMX_EXPORTER_VERSION}/jmx_prometheus_javaagent-${JMX_EXPORTER_VERSION}.jar" \
       -o /opt/prometheus/jmx-exporter.jar

COPY --chown=edgeone:root prometheus_zk.yml /opt/prometheus/

ENV SERVER_JVMFLAGS='-javaagent:/opt/prometheus/jmx-exporter.jar=7071:/opt/prometheus/prometheus_zk.yml'

# Set default ownership to 1000:1000
RUN chown -R edgeone:edgeone /opt/zookeeper

WORKDIR /opt/zookeeper

VOLUME ["/opt/zookeeper/conf", "/opt/zookeeper/data"]

USER 1000

COPY --chown=edgeone:root startup.sh /app/startup.sh
COPY --chown=edgeone:root service.json /app/service.json
COPY --chown=edgeone:root config/logback.xml /opt/zookeeper/conf/logback.xml

RUN chmod +x /app/startup.sh
