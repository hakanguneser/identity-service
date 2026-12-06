# syntax=docker/dockerfile:1
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app

# GitHub Packages credentials for gastroblue-parent and gastroblue-commons.
# The token is a BuildKit secret (compose build.secrets: github_token). It is exposed only as an
# environment variable of the mvn RUN step: it never appears in the build log, in the build args
# or in any image layer. settings.xml holds only ${env.*} placeholders.
ARG GITHUB_ACTOR
ENV GITHUB_ACTOR=${GITHUB_ACTOR}
RUN mkdir -p /root/.m2 && printf '%s\n' \
    '<settings>' \
    '  <servers>' \
    '    <server>' \
    '      <id>github</id>' \
    '      <username>${env.GITHUB_ACTOR}</username>' \
    '      <password>${env.GITHUB_TOKEN}</password>' \
    '    </server>' \
    '  </servers>' \
    '</settings>' > /root/.m2/settings.xml

# .mvn/rrf/groupId-github.txt: the github repository is asked only for com.gastroblue artifacts
# (Maven remote repository filter, enabled on the mvn command below).
COPY .mvn ./.mvn
COPY pom.xml .
COPY src ./src

# The local Maven repository is a BuildKit cache mount: it survives between builds on the same host,
# also when pom.xml changes, so dependencies are not downloaded again on every deploy.
RUN --mount=type=cache,target=/root/.m2/repository,id=gastroblue-m2,sharing=locked \
    --mount=type=secret,id=github_token,env=GITHUB_TOKEN,required=true \
    mvn -B clean package -DskipTests \
        -Daether.remoteRepositoryFilter.groupId=true \
        -Daether.remoteRepositoryFilter.groupId.basedir=/app/.mvn/rrf


FROM eclipse-temurin:21-jre
WORKDIR /app

ENV JAVA_OPTS="-XX:+UseContainerSupport -XX:MaxRAMPercentage=75"

COPY --from=build /app/target/*.jar app.jar

EXPOSE 7102
ENTRYPOINT ["sh", "-c", "java $JAVA_OPTS  -jar app.jar"]
