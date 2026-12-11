FROM dart:stable AS dart
WORKDIR /src
COPY packages/schulpult_school/ ./
RUN dart pub get && dart compile exe bin/snapshot.dart -o /school-fetch

FROM python:3.13-slim
WORKDIR /app
COPY --from=dart /school-fetch /app/school-fetch
COPY server/light/*.py /app/
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 TZ=Europe/Vienna
USER 1000:1000
ENTRYPOINT ["python", "/app/main.py"]
