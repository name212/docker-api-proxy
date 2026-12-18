// Copyright 2026
// license that can be found in the LICENSE file.

package app

import (
	"context"
	"fmt"
	"os"
	"strings"

	flag "github.com/spf13/pflag"

	initauth "github.com/name212/docker-api-proxy/internal/auth"
	"github.com/name212/docker-api-proxy/internal/proxy"
	"github.com/name212/docker-api-proxy/pkg/auth"
	"github.com/name212/docker-api-proxy/pkg/utils/permissions"
)

var (
	Version = "dev"
)

func usage() {
	fmt.Fprintf(os.Stderr, "Usage of %s:\n", os.Args[0])
	flag.PrintDefaults()
	fmt.Fprintf(os.Stderr, `
For use docker-api-proxy for docker-cli you should:
  Pass env DOCKER_HOST with address to proxy (see unixSocketPath/bindAddress params)
    If you use unixSocketPath, DOCKER_HOST should contains prefix unix:// like
      unix:///run/docker-api-proxy.socket
    If you use bindAddress, DOCKER_HOST should contains prefix tcp:// like
      tcp://127.0.0.1:8081
  Pass env DOCKER_CUSTOM_HEADERS with X-Auth-Token header. Header value is user token from usersConfigPath
Example:
  export DOCKER_CUSTOM_HEADERS="X-Auth-Token=EXAMPLE-T0Ken-1111"
  export DOCKER_HOST="from unixSocketPath/bindAddress params with required proto prefix"
  docker image ls
`)
}

func GetProxyConfigFromArgs(ctx context.Context) (*proxy.Config, *auth.Authorizer, error) {
	if err := setLogger(&loggerConfig{}); err != nil {
		return nil, nil, err
	}

	flag.Usage = usage

	rolesList := initauth.RolesDescriptor.RolesDescriptions()
	rolesSeparator := "	    - "
	rolesListStr := strings.Join(rolesList, "\n"+rolesSeparator)
	rolesListStr = fmt.Sprintf("%s%s", rolesSeparator, rolesListStr)

	serverConfigPath := flag.StringP(
		"proxy-config-path",
		"c",
		"",
		fmt.Sprintf(`YAML proxy config. Another server options will skip if passed
  Format:
    unixSocketPath: path to create unix-socket for handle requests. If passed bindAddress should not set
    bindAddress: address to bind proxy. If passed unixSocketPath should not set
	dockerAddress: address or unix-socket path to docker server.
	  By default: /run/docker.sock
	pidFile: if passed, write proxy pid to file
    usersConfigPath: path to users config file. Required. Should have owner root:root and 600 permission
	Format:
	  users: list of users
	  - name: name or description of user
	  - token: token for auth user (token should be len >= 16)
	  - roles: list of available roles:
%s
	logLevel: level of logger, default DEBUG
	  if passed via config some logs can be printed with debug level before full init
	  Can be:
	  - DEBUG
	  - INFO
	  - WARN
	  - ERROR
	logFormat: format log messages, Default json
      if passed via config some logs can be printed with text format level before full init
      Can be:
      - text
      - json
`, rolesListStr))

	appConfig := &Config{}
	argsAppConfig := appConfig
	logConf := &loggerConfig{}

	var showVersion bool

	flag.BoolVarP(&showVersion, "version", "v", false, "Show version and exit")
	flag.StringVar(&appConfig.PIDFIle, "server-pid-file", "", "same pidFile in proxy config")
	flag.StringVar(&appConfig.UnixSocketPath, "server-unix-socket-path", "", "same unixSocketPath in proxy config")
	flag.StringVar(&appConfig.BindAddress, "server-bind-address", "", "same bindAddress in proxy config")
	flag.StringVar(&appConfig.DockerAddress, "docker-address", DefaultDockerUNIXSocket, "same dockerAddress in proxy config")
	flag.StringVar(&appConfig.UsersConfigPath, "server-users-config-path", "", "same usersConfigPath in proxy config")
	flag.StringVar(&logConf.level, "log-level", defaultLogLevel, "same logLevel in proxy config")
	flag.StringVar(&logConf.format, "log-format", defaultFormatJSON, "same logFormat in proxy config")

	flag.Parse()

	if showVersion {
		fmt.Printf("%s\n", Version)
		os.Exit(0)
	}

	if err := permissions.IsRunAsRoot(); err != nil {
		return nil, nil, err
	}

	if serverConfigPath != nil && *serverConfigPath != "" {
		var err error
		appConfig, err = ReadAppConfigFromFile(ctx, *serverConfigPath)
		if err != nil {
			return nil, nil, err
		}

		logLevel := appConfig.LogLevel
		logFormat := appConfig.LogFormat

		if logLevel == "" {
			logLevel = argsAppConfig.LogLevel
		}

		if logFormat == "" {
			logFormat = argsAppConfig.LogFormat
		}

		logConf = &loggerConfig{
			level:  logLevel,
			format: logFormat,
		}
	}

	if err := initLogger(logConf); err != nil {
		return nil, nil, err
	}

	if err := writePIDFile(appConfig.PIDFIle); err != nil {
		return nil, nil, err
	}

	return GetProxyConfig(ctx, appConfig)
}
