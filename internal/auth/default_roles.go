// Copyright 2026
// license that can be found in the LICENSE file.

package auth

import (
	"net/http"

	"github.com/name212/docker-api-proxy/pkg/auth/roles"
	"github.com/name212/docker-api-proxy/pkg/utils/re"
)

var (
	getOnly     = roles.CreateMethodsOneRegexp([]string{http.MethodGet})
	postOnly    = roles.CreateMethodsOneRegexp([]string{http.MethodPost})
	deleteOnly  = roles.CreateMethodsOneRegexp([]string{http.MethodDelete})
	getHeadOnly = roles.CreateMethodsOneRegexp([]string{http.MethodGet, http.MethodHead})
)

func getDefaultRoles() roles.RolesMap {
	healthChecker := roles.NewRole(
		999,
		"access to health method as ping",
		[]*roles.AllowPath{
			roles.NewAllowPath(
				re.MustCompile("/_ping"),
				getHeadOnly,
			),
		},
	)

	root := roles.NewRole(
		0,
		"full access to docker API",
		[]*roles.AllowPath{
			roles.NewAllowPath(
				re.MustCompile(".+"),
				[]*re.Regexp{
					re.MustCompile(".+"),
				},
			),
		},
	)

	composeDeployer := roles.NewRole(
		100,
		"minimal privileges for docker compose deploy without exec, logs, build, and volume deletion",
		[]*roles.AllowPath{
			roles.NewAllowPath(
				re.MustCompile(`^/(version|info)$`),
				getHeadOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/images/(json|.+/json)$`),
				getOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/images/create$`),
				postOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/distribution/.+/json$`),
				getOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/networks(/[^/]+)?$`),
				roles.CreateMethodsOneRegexp([]string{
					http.MethodGet,
					http.MethodDelete,
				}),
			),
			roles.NewAllowPath(
				re.MustCompile(`^/networks/[^/]+/(connect|disconnect)$`),
				postOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/networks/create$`),
				postOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/volumes(/[^/]+)?$`),
				getOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/volumes/create$`),
				postOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/containers/(json|[^/]+/json)$`),
				getOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/containers/create$`),
				postOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/containers/[^/]+/(start|stop|restart|kill|wait|rename)$`),
				postOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/containers/[^/]+$`),
				deleteOnly,
			),
			roles.NewAllowPath(
				re.MustCompile(`^/events$`),
				getOnly,
			),
		},
		healthChecker,
	)

	return roles.RolesMap{
		"healthChecker":   healthChecker,
		"composeDeployer": composeDeployer,
		"root":            root,
	}
}
