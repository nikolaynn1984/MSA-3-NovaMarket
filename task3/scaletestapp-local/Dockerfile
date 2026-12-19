FROM mirror.gcr.io/library/golang:1.23-alpine AS build
WORKDIR /app
COPY go.mod ./
COPY main.go ./
RUN go build -o scaletestapp .

FROM mirror.gcr.io/library/alpine:3.20
COPY --from=build /app/scaletestapp /usr/local/bin/scaletestapp
EXPOSE 8080
ENTRYPOINT ["scaletestapp"]
