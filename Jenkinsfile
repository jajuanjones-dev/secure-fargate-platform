// =====================================================================
// Secure Fargate Platform: CI/CD pipeline (pipeline as code)
//
// Steps 18-19: on every push to main
//   1. Version : tag = the git commit SHA (every image traces back to exact code)
//   2. Build   : docker build (native ARM64 on the Graviton Jenkins server)
//   3. Push    : borrow the push-only role and push to ECR (skips if the tag exists,
//                because tags are immutable)
// Step 20 will add: Terraform deploy to dev -> manual approval -> prod.
// =====================================================================
pipeline {
  agent any

  options {
    disableConcurrentBuilds()                       // one run at a time
    buildDiscarder(logRotator(numToKeepStr: '20'))  // keep the last 20 runs
    timeout(time: 30, unit: 'MINUTES')              // never hang forever
  }

  // Jenkins has no open ports, so it checks GitHub for new commits every ~5 minutes
  triggers {
    pollSCM('H/5 * * * *')
  }

  environment {
    AWS_REGION   = 'us-east-1'
    ECR_REGISTRY = '905360293380.dkr.ecr.us-east-1.amazonaws.com'
    ECR_REPO     = "${ECR_REGISTRY}/sfp-app"
  }

  stages {
    stage('Version') {
      steps {
        script {
          env.IMAGE_TAG = sh(script: 'git rev-parse --short=12 HEAD', returnStdout: true).trim()
        }
        echo "Image tag for this run: ${env.IMAGE_TAG}"
      }
    }

    stage('Build image') {
      steps {
        dir('app') {
          sh 'docker build -t "sfp-app:${IMAGE_TAG}" .'
        }
      }
    }

    stage('Push to ECR') {
      environment {
        AWS_PROFILE = 'sfp-ci-push' // borrowed badge: can only push to the sfp-app repo
      }
      steps {
        sh '''
          set -e
          aws sts get-caller-identity --query Arn --output text

          if aws ecr describe-images --repository-name sfp-app --image-ids imageTag="${IMAGE_TAG}" >/dev/null 2>&1; then
            echo "Image ${IMAGE_TAG} already exists in ECR (tags are immutable), skipping push."
          else
            aws ecr get-login-password --region "$AWS_REGION" \
              | docker login --username AWS --password-stdin "$ECR_REGISTRY"
            docker tag "sfp-app:${IMAGE_TAG}" "${ECR_REPO}:${IMAGE_TAG}"
            docker push "${ECR_REPO}:${IMAGE_TAG}"
          fi
        '''
      }
    }
  }

  post {
    always {
      sh 'docker logout "$ECR_REGISTRY" >/dev/null 2>&1 || true' // don't leave registry credentials on disk
      sh 'docker image prune -f >/dev/null 2>&1 || true'          // clean up build leftovers
    }
  }
}
