// Copyright 2026
// license that can be found in the LICENSE file.

package proxy

import (
	"net/http"

	"github.com/name212/docker-api-proxy/pkg/utils/request"
	"github.com/name212/docker-api-proxy/pkg/utils/strings"
)

const requestIDKey = "proxy_request_id"

func getRequestID(r *http.Request) string {
	return request.GetStringFromRequestCtx(r, requestIDKey)
}

func (p *Proxy) getAddRequestIDMiddleware() func(next http.Handler) http.Handler {
	return func(next http.Handler) http.Handler {
		return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			next.ServeHTTP(
				w,
				request.AddStringToRequestCtx(
					r,
					requestIDKey,
					strings.RandString(16),
				),
			)
		})
	}
}
