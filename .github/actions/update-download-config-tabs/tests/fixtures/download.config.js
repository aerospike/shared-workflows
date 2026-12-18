export const products = [
                {
                    fullName: "Aerospike Graph Bulk Loader",
                    shortName: "Graph Bulk Loader",
                    value: "aerospike-graph-bulk-loader",
                    param: "loader",
                    minVersion: "1.1.0",
                    exclude: ["2.4.0", "2.4.1"],
                },
        //             examples: "https://github.com/aerospike/aerospike-vector-search-examples/"
        //         },
        //         {
        //             fullName: "AVS CLI Tool (asvec)",
        //             shortName: "AVS CLI Tool",
        //             value: "asvec",
        //             param: "asvec",
        //             minVersion: "1.1.0",
        //             selections: [{key: 'os', value: "System"}],
        //             hasCPU: true,
        //             archive: true,
        //         },
                {
                    fullName: "Aerospike Java Client Library",
                    shortName: "Java Client Library",
                    value: "aerospike-client-java",
                    param: "java",
                    minVersion: "4.5.0",
                    github: true,
                    description:
                        "is a database client library for building Java/JVM applications that store and retrieve data from an Aerospike cluster.\n\nJava Client Library can be added as a dependency to your project.\n\nThe following are settings for various popular project configurations:",
                    tabs: [
                        {
                            name: "Maven",
                            text: "Add the following dependency to your `pom.xml`:",
                            code: "``` xml\n<dependencies>\n  <dependency>\n    <groupId>com.aerospike</groupId>\n    <artifactId>aerospike-client-jdk21</artifactId>\n    <version>10.6.0</version>\n  </dependency>\n</dependencies>\n```",
                        },
                        {
                            name: "Ivy",
                            text: "Add the following to your `ivy.xml`:",
                            code: '``` xml\n<dependencies>\n  <dependency org="com.aerospike" name="aerospike-client-jdk21" revision="10.6.0" />\n</dependencies>\n```',
                        },
                        {
                            name: "Gradle",
                            text: "Add the following to your `build.gradle`:",
                            code: '``` java\nrepositories {\n mavenCentral()\n}\n\ndependencies {\n  compile "com.aerospike:aerospike-client-jdk21:10.6.0"\n}\n```',
                        },
                        {
                            name: "SBT",
                            text: "Add the following to your `build.sbt`:",
                            code: '``` java\nlibraryDependencies += "com.aerospike" % "aerospike-client-jdk21" % "10.6.0"\n```',
                        },
                        {
                            name: "Leiningen",
                            text: "Add the following to your `project.clj`:",
                            code: '``` java\n:dependencies [[com.aerospike/aerospike-client-jdk21 "10.6.0"]]\n```',
                        },
                    ],
                    extradescription:
                        "Other released archived jars are found in these locations:\n * [Aerospike Java Client Library(JDK21) with Bouncy Castle cryptographic APIs](https://central.sonatype.com/artifact/com.aerospike/aerospike-client-bc-jdk21/versions)\n * [Aerospike Java Client Library(JDK8) with Bouncy Castle cryptographic APIs](https://central.sonatype.com/artifact/com.aerospike/aerospike-client-bc-jdk8/versions)\n * [Aerospike Java Client Library versions 8.0.0 & older](https://central.sonatype.com/artifact/com.aerospike/aerospike-client/versions)\n * [Aerospike Java Client Library versions 8.0.0 & older with Bouncy Castle cryptographic APIs](https://central.sonatype.com/artifact/com.aerospike/aerospike-client-bc/versions)",
                    apiDocumentationJDK21:
                        "https://javadoc.io/doc/com.aerospike/aerospike-client-jdk21/latest/index.html",
                    apiDocumentationJDK8:
                        "https://javadoc.io/doc/com.aerospike/aerospike-client-jdk8/latest/index.html",
                    documentation: "https://aerospike.com/docs/develop/client/java/install/",
                    releaseNotes: "https://github.com/aerospike/aerospike-client-java/releases",
                    jdk21: "https://central.sonatype.com/artifact/com.aerospike/aerospike-client-jdk21/versions",
                    jdk8: "https://central.sonatype.com/artifact/com.aerospike/aerospike-client-jdk8/versions",
                },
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
];
