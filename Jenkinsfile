pipeline {
    agent any

    // The infra pipeline passes these in after `terraform apply`.
    // If left empty, the job falls back to the global Jenkins variables of the same name.
    parameters {
        string(name: 'EC2_PRIVATE_IP', defaultValue: '', description: 'Private IP of the app server')
        string(name: 'BASTION_HOST_IP', defaultValue: '', description: 'Public IP of the bastion host')
    }

    environment {
        APP_HOST       = "${params.EC2_PRIVATE_IP ?: env.EC2_PRIVATE_IP}"
        BASTION_HOST   = "${params.BASTION_HOST_IP ?: env.BASTION_HOST_IP}"
        APP_NAME       = "${env.APP_NAME}"
        GIT_REPO       = "${env.GIT_REPO}"
        // Folder in the repo that holds the Dockerfile and the app code
        APP_SRC        = 'simple_nodejs_application'
        DEPLOY_DIR     = "/home/ubuntu/deployments/${env.APP_NAME}"
        CONTAINER_PORT = '3000'
        HOST_PORT      = '3000'
        VERSION_TAG    = "${env.BUILD_NUMBER}"
        // Accept a host key the first time, refuse it if it ever changes
        SSH_OPTS       = '-o StrictHostKeyChecking=accept-new'
    }

    stages {
        stage('Check Inputs') {
            steps {
                script {
                    if (!env.APP_HOST?.trim() || env.APP_HOST == 'null' || !env.BASTION_HOST?.trim() || env.BASTION_HOST == 'null') {
                        error('EC2_PRIVATE_IP and BASTION_HOST_IP must be set (as job parameters or global variables).')
                    }
                }
            }
        }

        stage('Clone Repository') {
            steps {
                cleanWs()
                git branch: 'main', url: "${GIT_REPO}"
            }
        }

        stage('Trust Bastion Host Key') {
            steps {
                // Options given on the ssh command line apply to the destination, not the -J jump host,
                // so the bastion's key has to be in known_hosts before we jump through it.
                sh """
                    mkdir -p ~/.ssh && chmod 700 ~/.ssh
                    ssh-keyscan -H ${BASTION_HOST} >> ~/.ssh/known_hosts
                """
            }
        }

        stage('Deploy to EC2 Through Bastion Host') {
            steps {
                // The key stays in Jenkins' ssh-agent; ProxyJump tunnels through the bastion,
                // so nothing (code or keys) is ever stored on the bastion itself.
                sshagent(['ssh-to-access-the-private-ec2']) {
                    sh """
                        ssh ${SSH_OPTS} -J ubuntu@${BASTION_HOST} ubuntu@${APP_HOST} \\
                            'rm -rf ${DEPLOY_DIR} && mkdir -p ${DEPLOY_DIR}'

                        # Copy only what the image needs, not the whole repo
                        scp ${SSH_OPTS} -o ProxyJump=ubuntu@${BASTION_HOST} -r \\
                            ${APP_SRC}/Dockerfile ${APP_SRC}/nodeapp \\
                            ubuntu@${APP_HOST}:${DEPLOY_DIR}/

                        ssh ${SSH_OPTS} -J ubuntu@${BASTION_HOST} ubuntu@${APP_HOST} bash -s << 'EOF'
set -e
cd ${DEPLOY_DIR}

docker build -t ${APP_NAME}:${VERSION_TAG} .

docker stop ${APP_NAME} || true
docker rm ${APP_NAME} || true

docker run -d --name ${APP_NAME} \\
    -p ${HOST_PORT}:${CONTAINER_PORT} \\
    --restart unless-stopped \\
    ${APP_NAME}:${VERSION_TAG}

# Keep the 3 newest builds so we can roll back; remove older ones
docker images ${APP_NAME} --format '{{.Tag}}' | sort -rn | tail -n +4 | xargs -r -I{} docker rmi ${APP_NAME}:{} || true
docker image prune -f || true
EOF
                    """
                }
            }
        }

        stage('Verify Deployment') {
            steps {
                // Check that the app actually answers HTTP, not just that a container exists
                sshagent(['ssh-to-access-the-private-ec2']) {
                    sh """
                        ssh ${SSH_OPTS} -J ubuntu@${BASTION_HOST} ubuntu@${APP_HOST} bash -s << 'EOF'
for attempt in 1 2 3 4 5 6 7 8 9 10; do
    if curl -fsS http://localhost:${HOST_PORT}/ > /dev/null; then
        echo "${APP_NAME} build ${VERSION_TAG} is responding on port ${HOST_PORT}"
        exit 0
    fi
    sleep 3
done
echo "${APP_NAME} did not respond on port ${HOST_PORT}. Last container logs:"
docker logs --tail 50 ${APP_NAME} || true
exit 1
EOF
                    """
                }
            }
        }
    }

    post {
        success {
            echo "App deployed successfully (build ${env.BUILD_NUMBER})!"
        }
        failure {
            echo 'Deployment failed. To roll back, run the previous image tag on the app server (see README).'
        }
        always {
            cleanWs()
        }
    }
}
