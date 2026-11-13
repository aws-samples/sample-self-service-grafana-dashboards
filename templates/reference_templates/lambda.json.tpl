{
  "title": "${title}",
  "uid": "${uid}",
  "timezone": "browser",
  "editable": true,
  "graphTooltip": 1,
  "refresh": "1m",
  "liveNow": false,
  "schemaVersion": 39,
  "time": {
    "from": "now-3h",
    "to": "now"
  },
  "timepicker": {},
  "templating": {
    "list": [
      {
        "name": "region",
        "label": "Region",
        "type": "custom",
        "current": {
          "text": "${region}",
          "value": "${region}",
          "selected": true
        },
        "options": [],
        "query": "${regions_csv}",
        "multi": false,
        "includeAll": false,
        "allowCustomValue": false
      },
      {
        "name": "account_id",
        "label": "Account",
        "type": "custom",
        "current": {
          "text": "All",
          "value": "$__all",
          "selected": true
        },
        "options": [],
        "query": "${account_id_query}",
        "includeAll": true,
        "allValue": "${account_id_all_value}",
        "allowCustomValue": false,
        "multi": false
      }
    ]
  },
  "panels": [
    {
      "type": "text",
      "title": "Scope",
      "gridPos": {
        "h": 3,
        "w": 24,
        "x": 0,
        "y": 0
      },
      "options": {
        "mode": "markdown",
        "content": "**Team:** `${team_name}`  |  **Application:** `${app_name}`  |  **Region:** `$region`\n\nScoped by tag **`${application_tag_key}` = `${application_tag_value}`** (mode: `${scope_mode}`). Only resources carrying this tag appear here. A missing resource almost always means a missing or misspelled tag \u2014 verify the tag, then wait for the next refresh; no pipeline re-run is needed.\n\nRegion selector: **${regions_csv}**. With a CloudWatch centralization rule, pick the destination Region; it holds metrics from every source account and Region the rule covers."
      },
      "transparent": true
    },
    {
      "title": "Invocations",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 3
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "sum by (\"FunctionName\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"Invocations\", \"@instrumentation.@name\"=\"cloudwatch.aws/lambda\", \"FunctionName\"!=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{FunctionName}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/Lambda",
          "metricName": "Invocations",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "short",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Errors",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 3
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "sum by (\"FunctionName\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"Errors\", \"@instrumentation.@name\"=\"cloudwatch.aws/lambda\", \"FunctionName\"!=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{FunctionName}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/Lambda",
          "metricName": "Errors",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "short",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          },
          "thresholds": {
            "mode": "absolute",
            "steps": [
              {
                "color": "green",
                "value": null
              },
              {
                "color": "red",
                "value": 1
              }
            ]
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Throttles",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 11
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "sum by (\"FunctionName\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"Throttles\", \"@instrumentation.@name\"=\"cloudwatch.aws/lambda\", \"FunctionName\"!=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{FunctionName}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/Lambda",
          "metricName": "Throttles",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "short",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          },
          "thresholds": {
            "mode": "absolute",
            "steps": [
              {
                "color": "green",
                "value": null
              },
              {
                "color": "red",
                "value": 1
              }
            ]
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Duration \u2014 Average (ms)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 11
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_avg(sum by (\"FunctionName\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"Duration\", \"@instrumentation.@name\"=\"cloudwatch.aws/lambda\", \"FunctionName\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{FunctionName}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/Lambda",
          "metricName": "Duration",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "ms",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Duration \u2014 Maximum (ms)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 19
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_quantile(1, sum by (\"FunctionName\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"Duration\", \"@instrumentation.@name\"=\"cloudwatch.aws/lambda\", \"FunctionName\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{FunctionName}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/Lambda",
          "metricName": "Duration",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "ms",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Concurrent Executions",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 19
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "histogram_quantile(1, sum by (\"FunctionName\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"ConcurrentExecutions\", \"@instrumentation.@name\"=\"cloudwatch.aws/lambda\", \"FunctionName\"!=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{FunctionName}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/Lambda",
          "metricName": "ConcurrentExecutions",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "short",
          "custom": {
            "drawStyle": "line",
            "lineInterpolation": "linear",
            "lineWidth": 2,
            "fillOpacity": 10,
            "gradientMode": "none",
            "spanNulls": false,
            "showPoints": "auto",
            "pointSize": 5,
            "axisPlacement": "auto",
            "axisLabel": "",
            "axisSoftMin": 0,
            "scaleDistribution": {
              "type": "linear"
            },
            "stacking": {
              "mode": "none",
              "group": "A"
            },
            "lineStyle": {
              "fill": "solid"
            },
            "hideFrom": {
              "tooltip": false,
              "viz": false,
              "legend": false
            }
          },
          "color": {
            "mode": "palette-classic"
          }
        },
        "overrides": []
      },
      "options": {
        "tooltip": {
          "mode": "multi",
          "sort": "desc"
        },
        "legend": {
          "displayMode": "list",
          "placement": "bottom",
          "showLegend": true,
          "calcs": []
        }
      },
      "pluginVersion": "10.4.0"
    },
    {
      "title": "Async Events Dropped",
      "gridPos": {
        "h": 5,
        "w": 12,
        "x": 0,
        "y": 27
      },
      "datasource": {
        "type": "cloudwatch",
        "uid": "${data_source_uid}"
      },
      "targets": [
        {
          "refId": "A",
          "datasource": {
            "type": "cloudwatch",
            "uid": "${data_source_uid}"
          },
          "queryMode": "Metrics",
          "type": "promqlQuery",
          "metricQueryType": 2,
          "metricEditorMode": 1,
          "promqlExpression": "sum by (\"FunctionName\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"AsyncEventsDropped\", \"@instrumentation.@name\"=\"cloudwatch.aws/lambda\", \"FunctionName\"!=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{FunctionName}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/Lambda",
          "metricName": "AsyncEventsDropped",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "stat",
      "fieldConfig": {
        "defaults": {
          "unit": "none",
          "thresholds": {
            "mode": "absolute",
            "steps": [
              {
                "color": "green",
                "value": null
              },
              {
                "color": "red",
                "value": 1
              }
            ]
          },
          "color": {
            "mode": "thresholds"
          },
          "noValue": "0"
        },
        "overrides": []
      },
      "options": {
        "reduceOptions": {
          "calcs": [
            "lastNotNull"
          ],
          "fields": "",
          "values": false
        },
        "orientation": "auto",
        "textMode": "auto",
        "colorMode": "value",
        "graphMode": "area",
        "justifyMode": "auto"
      },
      "pluginVersion": "10.4.0"
    }
  ],
  "tags": [
    "${team_name}",
    "${app_name}",
    "lambda",
    "self-service"
  ]
}
