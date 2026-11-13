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
      "title": "CPU Utilization \u2014 Average (%)",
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
          "promqlExpression": "histogram_avg(sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"CPUUtilization\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "CPUUtilization",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "percent",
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
                "value": 70
              },
              {
                "color": "red",
                "value": 90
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
      "title": "CPU Utilization \u2014 Maximum (%)",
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
          "promqlExpression": "histogram_quantile(1, sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"CPUUtilization\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "CPUUtilization",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "percent",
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
                "value": 70
              },
              {
                "color": "red",
                "value": 90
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
      "title": "Network In (bytes)",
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
          "promqlExpression": "max by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (max_over_time({__name__=\"NetworkIn\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "NetworkIn",
          "id": "q_a",
          "hide": false
        }
      ],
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
      "title": "Network Out (bytes)",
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
          "promqlExpression": "max by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (max_over_time({__name__=\"NetworkOut\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "NetworkOut",
          "id": "q_a",
          "hide": false
        }
      ],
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
      "title": "Status Check Failed",
      "gridPos": {
        "h": 5,
        "w": 6,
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
          "promqlExpression": "histogram_avg(sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"StatusCheckFailed\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[60s])))",
          "range": true,
          "instant": false,
          "interval": "60s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "StatusCheckFailed",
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
    },
    {
      "title": "CPU Credit Balance (burstable)",
      "gridPos": {
        "h": 5,
        "w": 6,
        "x": 6,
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
          "promqlExpression": "histogram_quantile(0, sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"CPUCreditBalance\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "CPUCreditBalance",
          "id": "q_a",
          "hide": false
        }
      ],
      "description": "Only reported by burstable (T-family) instances.",
      "type": "stat",
      "fieldConfig": {
        "defaults": {
          "unit": "none",
          "thresholds": {
            "mode": "absolute",
            "steps": [
              {
                "color": "red",
                "value": null
              },
              {
                "color": "yellow",
                "value": 20
              },
              {
                "color": "green",
                "value": 50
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
      "title": "EBS Read Ops",
      "gridPos": {
        "h": 5,
        "w": 6,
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
          "promqlExpression": "avg by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (avg_over_time({__name__=\"EBSReadOps\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "EBSReadOps",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "ops",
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
      "title": "EBS Write Ops",
      "gridPos": {
        "h": 5,
        "w": 6,
        "x": 18,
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
          "promqlExpression": "avg by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (avg_over_time({__name__=\"EBSWriteOps\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "EBSWriteOps",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "ops",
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
      "title": "Status Check Failed \u2014 Instance",
      "gridPos": {
        "h": 5,
        "w": 6,
        "x": 0,
        "y": 24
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
          "promqlExpression": "histogram_avg(sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"StatusCheckFailed_Instance\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "StatusCheckFailed_Instance",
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
    },
    {
      "title": "Status Check Failed \u2014 System",
      "gridPos": {
        "h": 5,
        "w": 6,
        "x": 6,
        "y": 24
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
          "promqlExpression": "histogram_avg(sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"StatusCheckFailed_System\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "StatusCheckFailed_System",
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
    },
    {
      "title": "Status Check Failed \u2014 Attached EBS",
      "gridPos": {
        "h": 5,
        "w": 6,
        "x": 12,
        "y": 24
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
          "promqlExpression": "histogram_avg(sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"StatusCheckFailed_AttachedEBS\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "StatusCheckFailed_AttachedEBS",
          "id": "q_a",
          "hide": false
        }
      ],
      "description": "Only reported when the instance has an EBS volume attached.",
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
    },
    {
      "title": "EBS Read Bytes",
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
          "promqlExpression": "sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"EBSReadBytes\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "EBSReadBytes",
          "id": "q_a",
          "hide": false
        }
      ],
      "description": "DiskReadOps/DiskWriteOps are instance-store only and are not published by EBS-backed instances, so EBS byte throughput is shown instead.",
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
      "title": "EBS Write Bytes",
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
          "promqlExpression": "sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"EBSWriteBytes\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "EBSWriteBytes",
          "id": "q_a",
          "hide": false
        }
      ],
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
      "title": "EBS Byte Balance (%)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 37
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
          "promqlExpression": "histogram_avg(sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"EBSByteBalance%\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "EBSByteBalance%",
          "id": "q_a",
          "hide": false
        }
      ],
      "description": "Only reported by burstable-performance EBS volumes (gp2, baseline gp3). Not published for io1/io2 or provisioned-IOPS gp3 volumes.",
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "percent",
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
                "color": "red",
                "value": null
              },
              {
                "color": "yellow",
                "value": 20
              },
              {
                "color": "green",
                "value": 50
              }
            ]
          },
          "noValue": "not a burstable EBS volume"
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
      "title": "EBS I/O Balance (%)",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 37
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
          "promqlExpression": "histogram_avg(sum by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (sum_over_time({__name__=\"EBSIOBalance%\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s])))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "EBSIOBalance%",
          "id": "q_a",
          "hide": false
        }
      ],
      "description": "Only reported by burstable-performance EBS volumes (gp2, baseline gp3). Not published for io1/io2 or provisioned-IOPS gp3 volumes.",
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "percent",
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
                "color": "red",
                "value": null
              },
              {
                "color": "yellow",
                "value": 20
              },
              {
                "color": "green",
                "value": 50
              }
            ]
          },
          "noValue": "not a burstable EBS volume"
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
      "title": "Network Packets In",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 0,
        "y": 45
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
          "promqlExpression": "max by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (max_over_time({__name__=\"NetworkPacketsIn\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "NetworkPacketsIn",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "pps",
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
      "title": "Network Packets Out",
      "gridPos": {
        "h": 8,
        "w": 12,
        "x": 12,
        "y": 45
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
          "promqlExpression": "max by (\"InstanceId\", \"@aws.account\", \"@aws.region\") (max_over_time({__name__=\"NetworkPacketsOut\", \"@instrumentation.@name\"=\"cloudwatch.aws/ec2\", \"InstanceId\"!=\"\", \"AutoScalingGroupName\"=\"\", \"ImageId\"=\"\", \"InstanceType\"=\"\", ${promql_matchers}}[300s]))",
          "range": true,
          "instant": false,
          "interval": "300s",
          "format": "time_series",
          "legendFormat": "{{InstanceId}} ({{@aws.account}})",
          "region": "$region",
          "namespace": "AWS/EC2",
          "metricName": "NetworkPacketsOut",
          "id": "q_a",
          "hide": false
        }
      ],
      "type": "timeseries",
      "fieldConfig": {
        "defaults": {
          "unit": "pps",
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
    }
  ],
  "tags": [
    "${team_name}",
    "${app_name}",
    "ec2",
    "self-service"
  ]
}
