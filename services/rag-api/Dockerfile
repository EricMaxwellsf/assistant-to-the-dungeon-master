FROM golang:1.24-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY main.go ./
RUN CGO_ENABLED=0 GOOS=linux go build -trimpath -o /rag-api .

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=build /rag-api /rag-api
EXPOSE 8080
ENTRYPOINT ["/rag-api"]
