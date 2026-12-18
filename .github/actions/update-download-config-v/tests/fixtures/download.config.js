export const config = {
    options: [
        {
            fullName: "Aerospike Client Libraries",
            shortName: "Client Libraries",
            software: "client",
            download: [
                {
                    fullName: "Aerospike Go Client Library",
                    shortName: "Go Client Library",
                    value: "aerospike-client-go",
                    param: "go",
                    minVersion: "5.0.0",
                    github: true,
                    description:
                        "Database client library for building Go applications that store and retrieve data from an Aerospike cluster.\n\nGo Client Library is available via Github. Run the following to install the library using `go get`:\n\n```\ngo get github.com/aerospike/aerospike-client-go/v8\n```",
                    apiDocumentation:
                        "https://pkg.go.dev/github.com/aerospike/aerospike-client-go/v8",
                    documentation: "https://aerospike.com/docs/develop/client/go/install/",
                    releaseNotes: "https://github.com/aerospike/aerospike-client-go/releases/",
                    artifacts:
                        "https://pkg.go.dev/github.com/aerospike/aerospike-client-go/v8?tab=versions",
                },
            ],
        },
    ],
};
