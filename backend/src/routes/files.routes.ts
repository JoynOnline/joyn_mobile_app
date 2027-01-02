import { FastifyInstance } from 'fastify';
import {
  deleteFileHandler,
  getFileHandler,
  listFilesHandler,
  putFileHandler
} from '../controllers/files.controller.js';
import { FILE_BODY_LIMIT } from '../utils/file.utils.js';

// Business access and permissions depend on the owner type, so the handlers check them.
export async function filesRoutes(fastify: FastifyInstance) {
  fastify.addHook('onRequest', async (req, reply) => {
    try {
      await req.jwtVerify();
    } catch (err) {
      return reply.status(401).send({ success: false, message: 'Unauthorized access.' });
    }
  });

  fastify.get('/:owner/:id', listFilesHandler);
  fastify.get('/:owner/:id/:kind', getFileHandler);
  fastify.put('/:owner/:id/:kind', { bodyLimit: FILE_BODY_LIMIT }, putFileHandler);
  fastify.delete('/:owner/:id/:kind', deleteFileHandler);
}
