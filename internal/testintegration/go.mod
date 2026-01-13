module github.com/go-openapi/testify/v2/internal/testintegration/v2

go 1.26.0

require (
	github.com/aymanbagabas/go-udiff v0.2.0
	github.com/go-openapi/testify/enable/colors/v2 v2.4.0
	github.com/go-openapi/testify/v2 v2.9.1
	github.com/hexops/gotextdiff v1.0.3
	github.com/sergi/go-diff v1.3.1
	go.yaml.in/yaml/v3 v3.0.6
	pgregory.net/rapid v1.3.0
)

require (
	golang.org/x/sys v0.51.0 // indirect
	golang.org/x/term v0.49.0 // indirect
)

replace (
	github.com/go-openapi/testify/enable/colors/v2 => ../../enable/colors
	github.com/go-openapi/testify/v2 => ../..
)
