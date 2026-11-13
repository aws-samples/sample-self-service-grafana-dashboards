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
      "title": "Request Count",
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
          "promqlExpression": "sum by (\"LoadBalancer\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"RequestCount\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"LoadBalancer\"!=\"\", \"LoadBalancer\"=~\"app/.+\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{LoadBalancer}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/ApplicationELB",
          "metricName": "RequestCount",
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
      "title": "Target Response Time \u2014 Average (s)",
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
          "promqlExpression": "histogram_avg(sum by (\"LoadBalancer\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"TargetResponseTime\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"LoadBalancer\"!=\"\", \"LoadBalancer\"=~\"app/.+\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{LoadBalancer}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/ApplicationELB",
          "metricName": "TargetResponseTime",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "s",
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
                "color": "yellow",
                "value": 1
              },
              {
                "color": "red",
                "value": 2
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
      "title": "Target Response Time \u2014 Maximum (s)",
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
          "promqlExpression": "histogram_quantile(1, sum by (\"LoadBalancer\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"TargetResponseTime\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"LoadBalancer\"!=\"\", \"LoadBalancer\"=~\"app/.+\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{LoadBalancer}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/ApplicationELB",
          "metricName": "TargetResponseTime",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "s",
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
                "color": "yellow",
                "value": 1
              },
              {
                "color": "red",
                "value": 2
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
      "title": "HTTP 5XX (target)",
      "gridPos": {
        "h": 5,
        "w": 6,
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
          "promqlExpression": "sum by (\"LoadBalancer\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"HTTPCode_Target_5XX_Count\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"LoadBalancer\"!=\"\", \"LoadBalancer\"=~\"app/.+\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{LoadBalancer}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/ApplicationELB",
          "metricName": "HTTPCode_Target_5XX_Count",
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
                "color": "yellow",
                "value": 1
              },
              {
                "color": "red",
                "value": 10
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
    },
    {
      "title": "HTTP 5XX (ELB)",
      "gridPos": {
        "h": 5,
        "w": 6,
        "x": 18,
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
          "promqlExpression": "sum by (\"LoadBalancer\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"HTTPCode_ELB_5XX_Count\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"LoadBalancer\"!=\"\", \"LoadBalancer\"=~\"app/.+\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{LoadBalancer}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/ApplicationELB",
          "metricName": "HTTPCode_ELB_5XX_Count",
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
                "color": "yellow",
                "value": 1
              },
              {
                "color": "red",
                "value": 10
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
    },
    {
      "title": "Healthy Hosts",
      "gridPos": {
        "h": 5,
        "w": 12,
        "x": 0,
        "y": 16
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
          "promqlExpression": "sum by (\"TargetGroup\", \"@aws.account\", \"@aws.region\") (histogram_avg(sum_over_time({__name__=\"HealthyHostCount\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"TargetGroup\"!=\"\", \"LoadBalancer\"=~\"app/.+\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{TargetGroup}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/ApplicationELB",
          "metricName": "HealthyHostCount",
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
      "title": "Unhealthy Hosts",
      "gridPos": {
        "h": 5,
        "w": 12,
        "x": 12,
        "y": 16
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
          "promqlExpression": "sum by (\"TargetGroup\", \"@aws.account\", \"@aws.region\") (histogram_avg(sum_over_time({__name__=\"UnHealthyHostCount\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"TargetGroup\"!=\"\", \"LoadBalancer\"=~\"app/.+\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{TargetGroup}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/ApplicationELB",
          "metricName": "UnHealthyHostCount",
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
      "title": "Active Connections",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 21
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
          "promqlExpression": "sum by (\"LoadBalancer\", \"@aws.account\", \"@aws.region\") (histogram_sum(sum_over_time({__name__=\"ActiveConnectionCount\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"LoadBalancer\"!=\"\", \"LoadBalancer\"=~\"app/.+\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{LoadBalancer}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/ApplicationELB",
          "metricName": "ActiveConnectionCount",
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
      "title": "New Connections",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 21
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
          "promqlExpression": "sum by (\"LoadBalancer\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"NewConnectionCount\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"LoadBalancer\"!=\"\", \"LoadBalancer\"=~\"app/.+\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{LoadBalancer}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/ApplicationELB",
          "metricName": "NewConnectionCount",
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
      "title": "NLB \u2014 Processed Bytes",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 29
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
          "promqlExpression": "sum by (\"LoadBalancer\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"ProcessedBytes\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"LoadBalancer\"!=\"\", \"LoadBalancer\"=~\"net/.+\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{LoadBalancer}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/NetworkELB",
          "metricName": "ProcessedBytes",
          "id": "q_a",
          "hide": false
        }
      ],
      "description": "Populates only when this application owns a Network Load Balancer.",
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "bytes",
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
          "noValue": "no NLB for this application"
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
      "title": "NLB \u2014 TCP Target Resets",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 29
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
          "promqlExpression": "sum by (\"LoadBalancer\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"TCP_Target_Reset_Count\", \"@instrumentation.@name\"=\"cloudwatch.aws/elasticloadbalancing\", \"LoadBalancer\"!=\"\", \"LoadBalancer\"=~\"net/.+\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{LoadBalancer}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/NetworkELB",
          "metricName": "TCP_Target_Reset_Count",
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
          "noValue": "no NLB for this application"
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
    }
  ],
  "tags": [
    "${team_name}",
    "${app_name}",
    "alb",
    "nlb",
    "self-service"
  ]
}
