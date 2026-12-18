export const getArchive = (value) => {
    if (value.includes("php")) {
        return `https://download.aerospike.com/artifacts/aerospike-php-client/`;
    } else if (value.includes("voyager")) {
        return `https://aerospike.jfrog.io/artifactory/database-deb-prod-public-local/pool/`;
    } else {
        return `https://download.aerospike.com/artifacts/${value}`;
    }
};

export const getGithub = (value) => {
    let url = "https://github.com/aerospike/";
    if (value.includes("-proxy-")) {
        value = value.replace("-proxy-", "-");
        return url + value;
    }
    if (value === "aerospike-server-community") {
        value = "aerospike-server";
        return url + value;
    }
    return url + value;
};

export const config = {
    options: [
        {
            fullName: "Aerospike Client Libraries",
            shortName: "Client Libraries",
            software: "client",
            download: [
                {
                    fullName: "Aerospike Java SDK",
                    shortName: "Java SDK",
                    value: "aerospike-client-java-sdk",
                    param: "java-sdk",
                    minVersion: "1.1.0",
                    github: true,
                    description:
                        "is a database client library for building Java/JVM applications that store and retrieve data from an Aerospike cluster.\n\nJava SDK can be added as a dependency to your project.\n\nThe following are settings for various popular project configurations:",
                    tabs: [
                        {
                            name: "Maven",
                            text: "Add the following dependency to your `pom.xml`:",
                            code: "``` xml\n<dependencies>\n  <dependency>\n    <groupId>com.aerospike</groupId>\n    <artifactId>aerospike-client-sdk</artifactId>\n    <version>1.1.0</version>\n  </dependency>\n</dependencies>\n```",
                        },
                        {
                            name: "Ivy",
                            text: "Add the following to your `ivy.xml`:",
                            code: '``` xml\n<dependencies>\n  <dependency org="com.aerospike" name="aerospike-client-sdk" revision="1.1.0" />\n</dependencies>\n```',
                        },
                        {
                            name: "Gradle",
                            text: "Add the following to your `build.gradle`:",
                            code: '``` java\nrepositories {\n mavenCentral()\n}\n\ndependencies {\n  compile "com.aerospike:aerospike-client-sdk:1.1.0"\n}\n```',
                        },
                        {
                            name: "SBT",
                            text: "Add the following to your `build.sbt`:",
                            code: '``` java\nlibraryDependencies += "com.aerospike" % "aerospike-client-sdk" % "1.1.0"\n```',
                        },
                        {
                            name: "Leiningen",
                            text: "Add the following to your `project.clj`:",
                            code: '``` java\n:dependencies [[com.aerospike/aerospike-client-sdk "1.1.0"]]\n```',
                        },
                    ],
                    releaseNotes: "https://github.com/aerospike/aerospike-client-java-sdk/releases",
                    documentation: "https://aerospike.com/docs/develop/client/sdk/install/",
                    apiDocumentation:
                        "https://javadoc.io/doc/com.aerospike/aerospike-client-sdk/latest/com/aerospike/client/sdk/package-summary.html",
                    artifacts:
                        "https://central.sonatype.com/artifact/com.aerospike/aerospike-client-sdk/versions",
                },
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
                {
                    fullName: "Aerospike C# Client Library",
                    shortName: "C# Client Library",
                    value: "aerospike-client-csharp",
                    param: "csharp",
                    minVersion: "3.9.0",
                    github: true,
                    description:
                        "is a database client library for building C#/.NET applications that store and retrieve data from an Aerospike cluster.\n\nC# Client Library can be downloaded here. The compiled library is also available via [NuGet](https://www.nuget.org/packages/Aerospike.Client). To install, run the following command in the [Package Manager Console](http://docs.nuget.org/docs/start-here/using-the-package-manager-console):\n\n```\nPM> Install-Package Aerospike.Client\n```",
                    apiDocumentation:
                        "https://aerospike.com/apidocs/csharp/api/Aerospike.Client.html",
                    documentation: "https://aerospike.com/docs/develop/client/csharp/install/",
                    releaseNotes: "https://github.com/aerospike/aerospike-client-csharp/releases",
                    artifacts: "https://www.nuget.org/packages/Aerospike.Client",
                },
                // {
                //     fullName: "Aerospike Go Client Library",
                //     apiDocumentation: "https://pkg.go.dev/github.com/aerospike/aerospike-client-go/v7",
                // },
            ],
        },
    ],
};
